class VisitPhoto {
  const VisitPhoto({
    required this.id,
    required this.householdId,
    required this.path,
    required this.bytes,
  });

  final String id, householdId;
  final String path; // relative to the app documents directory
  final int bytes;

  factory VisitPhoto.fromMap(Map m) => VisitPhoto(
        id: m['id'] as String,
        householdId: m['householdId'] as String,
        path: m['path'] as String,
        bytes: m['bytes'] as int,
      );

  Map<String, dynamic> toMap() =>
      {'id': id, 'householdId': householdId, 'path': path, 'bytes': bytes};
}
