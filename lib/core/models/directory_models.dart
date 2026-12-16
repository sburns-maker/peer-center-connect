enum StaffAvailability { available, onCall, busy, offline }

class StaffMember {
  final String id;
  final String tenantId;
  final String name;
  final String extension;
  final String? directDid;
  final String department;
  final String officeName;
  final String? avatarUrl;
  final StaffAvailability availability;
  final bool hasMobileSoftphone;
  final bool hasDeskPhone;
  final bool isFavorite;

  const StaffMember({
    required this.id,
    required this.tenantId,
    required this.name,
    required this.extension,
    this.directDid,
    required this.department,
    required this.officeName,
    this.avatarUrl,
    required this.availability,
    this.hasMobileSoftphone = false,
    this.hasDeskPhone = true,
    this.isFavorite = false,
  });

  StaffMember copyWith({
    StaffAvailability? availability,
    bool? isFavorite,
  }) {
    return StaffMember(
      id: id,
      tenantId: tenantId,
      name: name,
      extension: extension,
      directDid: directDid,
      department: department,
      officeName: officeName,
      avatarUrl: avatarUrl,
      availability: availability ?? this.availability,
      hasMobileSoftphone: hasMobileSoftphone,
      hasDeskPhone: hasDeskPhone,
      isFavorite: isFavorite ?? this.isFavorite,
    );
  }
}
