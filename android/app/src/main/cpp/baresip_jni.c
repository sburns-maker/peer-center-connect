#include <jni.h>
#include <android/log.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <re.h>
#include <baresip.h>
#include <openssl/crypto.h>
#include <opus/opus.h>

#define LOG_TAG "PeerCenterBaresip"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGW(...) __android_log_print(ANDROID_LOG_WARN, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

#define MAX_CALL_SLOTS 8

struct call_slot {
    bool in_use;
    char call_id[128];
    struct call *call;
};

static JavaVM *g_jvm = NULL;
static jclass g_engine_cls = NULL;
static jmethodID g_on_native_event = NULL;

static pthread_mutex_t g_state_mtx = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_ready_cond = PTHREAD_COND_INITIALIZER;
static pthread_t g_re_thread;
static bool g_thread_started = false;
static bool g_initialized = false;
static bool g_init_done = false;
static int g_init_err = 0;

static char g_ca_path[512] = {0};
static char g_cfg_dir[512] = {0};
static char g_sip_domain[256] = {0};
static char g_sip_transport[16] = "tls";
static struct ua *g_ua = NULL;
static struct call_slot g_calls[MAX_CALL_SLOTS];

static const char *event_name(enum bevent_ev ev) {
    switch (ev) {
        case BEVENT_REGISTERING: return "registering";
        case BEVENT_REGISTER_OK: return "register_ok";
        case BEVENT_REGISTER_FAIL: return "register_fail";
        case BEVENT_UNREGISTERING: return "unregistering";
        case BEVENT_CALL_INCOMING: return "call_incoming";
        case BEVENT_CALL_OUTGOING: return "call_outgoing";
        case BEVENT_CALL_RINGING: return "call_ringing";
        case BEVENT_CALL_PROGRESS: return "call_progress";
        case BEVENT_CALL_ANSWERED: return "call_answered";
        case BEVENT_CALL_ESTABLISHED: return "call_established";
        case BEVENT_CALL_CLOSED: return "call_closed";
        case BEVENT_CALL_HOLD: return "call_held";
        case BEVENT_CALL_RESUME: return "call_resumed";
        case BEVENT_CALL_TRANSFER_FAILED: return "call_transfer_failed";
        default: return NULL;
    }
}

static void format_sip_uri(const char *target, char *out, size_t out_sz) {
    if (!target || !out || out_sz == 0) return;
    if (strncmp(target, "sip:", 4) == 0 || strncmp(target, "sips:", 5) == 0) {
        snprintf(out, out_sz, "%s", target);
        return;
    }
    if (strchr(target, '@') != NULL || g_sip_domain[0] == '\0') {
        snprintf(out, out_sz, "sip:%s", target);
        return;
    }
    snprintf(
        out, out_sz, "sip:%s@%s;transport=%s",
        target, g_sip_domain, g_sip_transport[0] ? g_sip_transport : "tls"
    );
}

static void track_call(struct call *call, char *out_id, size_t out_sz) {
    pthread_mutex_lock(&g_state_mtx);
    for (int i = 0; i < MAX_CALL_SLOTS; i++) {
        if (g_calls[i].in_use && g_calls[i].call == call) {
            snprintf(out_id, out_sz, "%s", g_calls[i].call_id);
            pthread_mutex_unlock(&g_state_mtx);
            return;
        }
    }
    const char *cid = call_id(call);
    for (int i = 0; i < MAX_CALL_SLOTS; i++) {
        if (!g_calls[i].in_use) {
            g_calls[i].in_use = true;
            g_calls[i].call = call;
            if (cid && cid[0] != '\0') {
                snprintf(g_calls[i].call_id, sizeof(g_calls[i].call_id), "%s", cid);
            } else {
                snprintf(g_calls[i].call_id, sizeof(g_calls[i].call_id), "sip-%p", (void *)call);
            }
            snprintf(out_id, out_sz, "%s", g_calls[i].call_id);
            pthread_mutex_unlock(&g_state_mtx);
            return;
        }
    }
    snprintf(out_id, out_sz, "%s", cid ? cid : "");
    pthread_mutex_unlock(&g_state_mtx);
}

static struct call *find_call_by_id(const char *call_id_str) {
    if (!call_id_str) return NULL;
    pthread_mutex_lock(&g_state_mtx);
    for (int i = 0; i < MAX_CALL_SLOTS; i++) {
        if (g_calls[i].in_use && strcmp(g_calls[i].call_id, call_id_str) == 0) {
            struct call *c = g_calls[i].call;
            pthread_mutex_unlock(&g_state_mtx);
            return c;
        }
    }
    pthread_mutex_unlock(&g_state_mtx);
    return NULL;
}

static void untrack_call(struct call *call) {
    pthread_mutex_lock(&g_state_mtx);
    for (int i = 0; i < MAX_CALL_SLOTS; i++) {
        if (g_calls[i].in_use && g_calls[i].call == call) {
            g_calls[i].in_use = false;
            g_calls[i].call = NULL;
            g_calls[i].call_id[0] = '\0';
        }
    }
    pthread_mutex_unlock(&g_state_mtx);
}

static void dispatch_to_kotlin(const char *type,
                               const char *call_id_str,
                               const char *remote_uri,
                               const char *display_name,
                               const char *detail) {
    if (!g_jvm || !g_engine_cls || !g_on_native_event || !type) return;

    JNIEnv *env = NULL;
    bool attached = false;
    jint status = (*g_jvm)->GetEnv(g_jvm, (void **)&env, JNI_VERSION_1_6);
    if (status == JNI_EDETACHED) {
        if ((*g_jvm)->AttachCurrentThread(g_jvm, &env, NULL) != 0) {
            return;
        }
        attached = true;
    } else if (status != JNI_OK) {
        return;
    }

    jstring jType = (*env)->NewStringUTF(env, type);
    jstring jCallId = (*env)->NewStringUTF(env, call_id_str ? call_id_str : "");
    jstring jUri = (*env)->NewStringUTF(env, remote_uri ? remote_uri : "");
    jstring jName = (*env)->NewStringUTF(env, display_name ? display_name : "");
    jstring jDetail = (*env)->NewStringUTF(env, detail ? detail : "");

    (*env)->CallStaticVoidMethod(
        env, g_engine_cls, g_on_native_event,
        jType, jCallId, jUri, jName, jDetail
    );

    (*env)->DeleteLocalRef(env, jType);
    (*env)->DeleteLocalRef(env, jCallId);
    (*env)->DeleteLocalRef(env, jUri);
    (*env)->DeleteLocalRef(env, jName);
    (*env)->DeleteLocalRef(env, jDetail);

    if (attached) {
        (*g_jvm)->DetachCurrentThread(g_jvm);
    }
}

static void bevent_handler(enum bevent_ev ev, struct bevent *event, void *arg) {
    (void)arg;
    const char *name = event_name(ev);
    if (!name) return;

    struct call *call = bevent_get_call(event);
    const char *txt = bevent_get_text(event);

    char cid_buf[128] = {0};
    const char *peer_uri = "";
    const char *peer_name = "";

    if (call) {
        track_call(call, cid_buf, sizeof(cid_buf));
        const char *u = call_peeruri(call);
        const char *n = call_peername(call);
        if (u) peer_uri = u;
        if (n) peer_name = n;
    }

    dispatch_to_kotlin(name, cid_buf, peer_uri, peer_name, txt ? txt : "");

    if (ev == BEVENT_CALL_CLOSED && call) {
        untrack_call(call);
    }
}

static void *baresip_loop_thread(void *arg) {
    (void)arg;
    int err = libre_init();
    if (err) {
        LOGE("libre_init failed: %d", err);
        pthread_mutex_lock(&g_state_mtx);
        g_init_err = err;
        g_init_done = true;
        pthread_cond_signal(&g_ready_cond);
        pthread_mutex_unlock(&g_state_mtx);
        return NULL;
    }

    if (g_cfg_dir[0] != '\0') {
        conf_path_set(g_cfg_dir);
    }

    char cfg_buf[4096];
    snprintf(
        cfg_buf, sizeof(cfg_buf),
        "audio_player\t\topensles,default\n"
        "audio_source\t\topensles,default\n"
        "audio_srate\t\t16000\n"
        "audio_channels\t\t1\n"
        "sip_trans_bsize\t\t128\n"
        "%s%s%s"
        "module\t\t\taccount\n"
        "module\t\t\tcontact\n"
        "module\t\t\tuuid\n"
        "module\t\t\tauconv\n"
        "module\t\t\tauresamp\n"
        "module\t\t\topus\n"
        "module\t\t\tg711\n"
        "module\t\t\topensles\n"
        "module\t\t\tsrtp\n"
        "module\t\t\tdtls_srtp\n"
        "module\t\t\tice\n"
        "module\t\t\tstun\n"
        "module\t\t\tturn\n"
        "module\t\t\tin_band_dtmf\n",
        (g_ca_path[0] != '\0') ? "sip_cafile\t\t" : "",
        (g_ca_path[0] != '\0') ? g_ca_path : "",
        (g_ca_path[0] != '\0') ? "\nsip_verify_server\tyes\n" : ""
    );

    err = conf_configure_buf((const uint8_t *)cfg_buf, strlen(cfg_buf));
    if (err) {
        LOGE("conf_configure_buf failed: %d", err);
        goto out;
    }

    re_thread_async_init(4);

    err = baresip_init(conf_config());
    if (err) {
        LOGE("baresip_init failed: %d", err);
        goto out;
    }

    err = ua_init("PeerCenterConnect/1.0", true, true, true);
    if (err) {
        LOGE("ua_init failed: %d", err);
        goto out;
    }

    err = conf_modules();
    if (err) {
        LOGE("conf_modules failed: %d", err);
        goto out;
    }

    err = bevent_register(bevent_handler, NULL);
    if (err) {
        LOGE("bevent_register failed: %d", err);
        goto out;
    }

    pthread_mutex_lock(&g_state_mtx);
    g_initialized = true;
    g_init_err = 0;
    g_init_done = true;
    pthread_cond_signal(&g_ready_cond);
    pthread_mutex_unlock(&g_state_mtx);

    LOGI("Baresip event loop started");
    re_main(NULL);
    LOGI("Baresip event loop exited");

out:
    pthread_mutex_lock(&g_state_mtx);
    if (!g_init_done) {
        g_init_err = err ? err : -1;
        g_init_done = true;
        pthread_cond_signal(&g_ready_cond);
    }
    g_initialized = false;
    g_ua = NULL;
    pthread_mutex_unlock(&g_state_mtx);

    bevent_unregister(bevent_handler);
    ua_stop_all(true);
    ua_close();
    module_app_unload();
    conf_close();
    baresip_close();
    mod_close();
    re_thread_async_close();
    libre_close();
    return NULL;
}

JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM *vm, void *reserved) {
    (void)reserved;
    g_jvm = vm;
    return JNI_VERSION_1_6;
}

JNIEXPORT jstring JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeGetEngineInfo(JNIEnv *env, jobject thiz) {
    (void)thiz;
    char info[256];
    snprintf(
        info, sizeof(info),
        "baresip %s / libre %s / %s / %s",
        baresip_version(),
        sys_libre_version_get(),
        OpenSSL_version(OPENSSL_VERSION),
        opus_get_version_string()
    );
    return (*env)->NewStringUTF(env, info);
}

JNIEXPORT jint JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeInit(
    JNIEnv *env, jobject thiz, jstring caBundlePath, jstring configDir) {
    (void)thiz;

    jclass localCls = (*env)->FindClass(env, "com/peercenter/connect/BaresipEngine");
    if (localCls && !g_engine_cls) {
        g_engine_cls = (jclass)(*env)->NewGlobalRef(env, localCls);
        g_on_native_event = (*env)->GetStaticMethodID(
            env, g_engine_cls, "onNativeEvent",
            "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)V"
        );
    }
    if (localCls) (*env)->DeleteLocalRef(env, localCls);

    pthread_mutex_lock(&g_state_mtx);
    if (g_initialized) {
        pthread_mutex_unlock(&g_state_mtx);
        return 0;
    }

    if (caBundlePath) {
        const char *ca = (*env)->GetStringUTFChars(env, caBundlePath, NULL);
        if (ca) {
            snprintf(g_ca_path, sizeof(g_ca_path), "%s", ca);
            (*env)->ReleaseStringUTFChars(env, caBundlePath, ca);
        }
    }
    if (configDir) {
        const char *cd = (*env)->GetStringUTFChars(env, configDir, NULL);
        if (cd) {
            snprintf(g_cfg_dir, sizeof(g_cfg_dir), "%s", cd);
            (*env)->ReleaseStringUTFChars(env, configDir, cd);
        }
    }

    g_init_done = false;
    g_init_err = 0;
    memset(g_calls, 0, sizeof(g_calls));

    if (!g_thread_started) {
        if (pthread_create(&g_re_thread, NULL, baresip_loop_thread, NULL) != 0) {
            pthread_mutex_unlock(&g_state_mtx);
            return -1;
        }
        g_thread_started = true;
    }

    while (!g_init_done) {
        pthread_cond_wait(&g_ready_cond, &g_state_mtx);
    }
    int err = g_init_err;
    pthread_mutex_unlock(&g_state_mtx);
    return err;
}

JNIEXPORT void JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeShutdown(JNIEnv *env, jobject thiz) {
    (void)env;
    (void)thiz;
    pthread_mutex_lock(&g_state_mtx);
    bool running = g_thread_started;
    pthread_mutex_unlock(&g_state_mtx);
    if (!running) return;

    re_thread_enter();
    re_cancel();
    re_thread_leave();

    pthread_join(g_re_thread, NULL);
    pthread_mutex_lock(&g_state_mtx);
    g_thread_started = false;
    g_initialized = false;
    pthread_mutex_unlock(&g_state_mtx);
}

JNIEXPORT jint JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeRegister(
    JNIEnv *env, jobject thiz,
    jstring jDomain, jint port, jstring jTransport,
    jstring jUsername, jstring jPassword, jstring jDisplayName, jboolean mobility) {
    (void)thiz;
    if (!g_initialized) return -1;

    const char *domain = (*env)->GetStringUTFChars(env, jDomain, NULL);
    const char *transport = (*env)->GetStringUTFChars(env, jTransport, NULL);
    const char *username = (*env)->GetStringUTFChars(env, jUsername, NULL);
    const char *password = (*env)->GetStringUTFChars(env, jPassword, NULL);
    const char *display = jDisplayName ? (*env)->GetStringUTFChars(env, jDisplayName, NULL) : "";

    snprintf(g_sip_domain, sizeof(g_sip_domain), "%s", domain ? domain : "");
    snprintf(g_sip_transport, sizeof(g_sip_transport), "%s",
             (transport && transport[0]) ? transport : "tls");

    char aor[1024];
    snprintf(
        aor, sizeof(aor),
        "\"%s\" <sip:%s@%s:%d;transport=%s>;auth_user=\"%s\";auth_pass=\"%s\";mediaenc=srtp-mand;regint=600;answermode=manual%s",
        display ? display : "",
        username ? username : "",
        g_sip_domain,
        (int)port,
        g_sip_transport,
        username ? username : "",
        password ? password : "",
        mobility ? ";regq=0.5" : ""
    );

    (*env)->ReleaseStringUTFChars(env, jDomain, domain);
    (*env)->ReleaseStringUTFChars(env, jTransport, transport);
    (*env)->ReleaseStringUTFChars(env, jUsername, username);
    (*env)->ReleaseStringUTFChars(env, jPassword, password);
    if (jDisplayName) (*env)->ReleaseStringUTFChars(env, jDisplayName, display);

    re_thread_enter();
    uag_set_extra_params(mobility ? "mobility=mobile" : "");
    if (g_ua) {
        ua_unregister(g_ua);
        ua_destroy(g_ua);
        g_ua = NULL;
    }
    int err = ua_alloc(&g_ua, aor);
    if (err == 0 && g_ua) {
        err = ua_register(g_ua);
    }
    re_thread_leave();
    return err;
}

JNIEXPORT void JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeUnregister(JNIEnv *env, jobject thiz) {
    (void)env;
    (void)thiz;
    if (!g_initialized) return;

    re_thread_enter();
    if (g_ua) {
        ua_unregister(g_ua);
        ua_destroy(g_ua);
        g_ua = NULL;
    }
    re_thread_leave();
}

JNIEXPORT jstring JNICALL
Java_com_peercenter_connect_BaresipEngine_nativePlaceCall(
    JNIEnv *env, jobject thiz, jstring jDestination) {
    (void)thiz;
    if (!g_initialized || !g_ua || !jDestination) {
        return (*env)->NewStringUTF(env, "");
    }

    const char *dest = (*env)->GetStringUTFChars(env, jDestination, NULL);
    char uri_buf[512];
    format_sip_uri(dest, uri_buf, sizeof(uri_buf));
    (*env)->ReleaseStringUTFChars(env, jDestination, dest);

    struct call *call = NULL;
    char call_id_buf[128] = {0};

    re_thread_enter();
    int err = ua_connect(g_ua, &call, NULL, uri_buf, VIDMODE_OFF);
    if (err == 0 && call) {
        track_call(call, call_id_buf, sizeof(call_id_buf));
    }
    re_thread_leave();

    return (*env)->NewStringUTF(env, call_id_buf);
}

JNIEXPORT jint JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeAnswerCall(
    JNIEnv *env, jobject thiz, jstring jCallId) {
    (void)thiz;
    if (!g_initialized || !g_ua || !jCallId) return -1;
    const char *cid = (*env)->GetStringUTFChars(env, jCallId, NULL);
    struct call *call = find_call_by_id(cid);
    (*env)->ReleaseStringUTFChars(env, jCallId, cid);
    if (!call) return -1;

    re_thread_enter();
    int err = ua_answer(g_ua, call, VIDMODE_OFF);
    re_thread_leave();
    return err;
}

JNIEXPORT void JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeRejectCall(
    JNIEnv *env, jobject thiz, jstring jCallId) {
    (void)thiz;
    if (!g_initialized || !g_ua || !jCallId) return;
    const char *cid = (*env)->GetStringUTFChars(env, jCallId, NULL);
    struct call *call = find_call_by_id(cid);
    (*env)->ReleaseStringUTFChars(env, jCallId, cid);
    if (!call) return;

    re_thread_enter();
    ua_hangup(g_ua, call, 486, "Busy Here");
    re_thread_leave();
}

JNIEXPORT void JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeHangupCall(
    JNIEnv *env, jobject thiz, jstring jCallId) {
    (void)thiz;
    if (!g_initialized || !g_ua || !jCallId) return;
    const char *cid = (*env)->GetStringUTFChars(env, jCallId, NULL);
    struct call *call = find_call_by_id(cid);
    (*env)->ReleaseStringUTFChars(env, jCallId, cid);
    if (!call) return;

    re_thread_enter();
    ua_hangup(g_ua, call, 0, NULL);
    re_thread_leave();
}

JNIEXPORT void JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeSetMute(
    JNIEnv *env, jobject thiz, jstring jCallId, jboolean muted) {
    (void)thiz;
    if (!g_initialized || !jCallId) return;
    const char *cid = (*env)->GetStringUTFChars(env, jCallId, NULL);
    struct call *call = find_call_by_id(cid);
    (*env)->ReleaseStringUTFChars(env, jCallId, cid);
    if (!call) return;

    re_thread_enter();
    struct audio *au = call_audio(call);
    if (au) audio_mute(au, muted);
    re_thread_leave();
}

JNIEXPORT jint JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeSetHold(
    JNIEnv *env, jobject thiz, jstring jCallId, jboolean held) {
    (void)thiz;
    if (!g_initialized || !jCallId) return -1;
    const char *cid = (*env)->GetStringUTFChars(env, jCallId, NULL);
    struct call *call = find_call_by_id(cid);
    (*env)->ReleaseStringUTFChars(env, jCallId, cid);
    if (!call) return -1;

    re_thread_enter();
    int err = call_hold(call, held);
    re_thread_leave();
    return err;
}

JNIEXPORT jint JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeSendDtmf(
    JNIEnv *env, jobject thiz, jstring jCallId, jchar digit) {
    (void)thiz;
    if (!g_initialized || !jCallId) return -1;
    const char *cid = (*env)->GetStringUTFChars(env, jCallId, NULL);
    struct call *call = find_call_by_id(cid);
    (*env)->ReleaseStringUTFChars(env, jCallId, cid);
    if (!call) return -1;

    re_thread_enter();
    int err = call_send_digit(call, (char)digit);
    re_thread_leave();
    return err;
}

JNIEXPORT jint JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeBlindTransfer(
    JNIEnv *env, jobject thiz, jstring jCallId, jstring jTarget) {
    (void)thiz;
    if (!g_initialized || !jCallId || !jTarget) return -1;
    const char *cid = (*env)->GetStringUTFChars(env, jCallId, NULL);
    const char *target = (*env)->GetStringUTFChars(env, jTarget, NULL);
    char uri_buf[512];
    format_sip_uri(target, uri_buf, sizeof(uri_buf));

    struct call *call = find_call_by_id(cid);

    int err = -1;
    if (call) {
        re_thread_enter();
        err = call_transfer(call, uri_buf);
        re_thread_leave();
    }

    (*env)->ReleaseStringUTFChars(env, jCallId, cid);
    (*env)->ReleaseStringUTFChars(env, jTarget, target);
    return err;
}

JNIEXPORT jint JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeAttendedTransfer(
    JNIEnv *env, jobject thiz, jstring jPrimaryCallId, jstring jConsultCallId) {
    (void)thiz;
    if (!g_initialized || !jPrimaryCallId || !jConsultCallId) return -1;
    const char *pid = (*env)->GetStringUTFChars(env, jPrimaryCallId, NULL);
    const char *cid = (*env)->GetStringUTFChars(env, jConsultCallId, NULL);
    struct call *primary = find_call_by_id(pid);
    struct call *consult = find_call_by_id(cid);

    int err = -1;
    if (primary && consult) {
        re_thread_enter();
        err = call_replace_transfer(consult, primary);
        re_thread_leave();
    }

    (*env)->ReleaseStringUTFChars(env, jPrimaryCallId, pid);
    (*env)->ReleaseStringUTFChars(env, jConsultCallId, cid);
    return err;
}

JNIEXPORT void JNICALL
Java_com_peercenter_connect_BaresipEngine_nativeNetworkChanged(
    JNIEnv *env, jobject thiz, jboolean hasConnectivity) {
    (void)env;
    (void)thiz;
    if (!g_initialized) return;

    re_thread_enter();
    if (hasConnectivity) {
        uag_reset_transp(true, true);
        if (g_ua) {
            ua_register(g_ua);
        }
    }
    re_thread_leave();
}
