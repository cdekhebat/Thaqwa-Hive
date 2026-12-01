class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.role,
    required this.name,
    required this.branchId,
    required this.driverCode,
    this.active = true,
    this.deleted = false,
  });

  final String uid;
  final String email;
  final String role;
  final String name;
  final String branchId;
  final String driverCode;
  final bool active;
  final bool deleted;

  factory AppUser.fromMap(String uid, Map<String, dynamic> data) {
    return AppUser(
      uid: uid,
      email: '${data['email'] ?? ''}',
      role: '${data['role'] ?? ''}',
      name: '${data['name'] ?? ''}',
      branchId: '${data['branch_id'] ?? ''}',
      driverCode: '${data['driver_code'] ?? ''}',
      active: data['active'] == true,
      deleted: data['deleted'] == true,
    );
  }
}
