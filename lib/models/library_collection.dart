class LibraryCollection {
  LibraryCollection({
    required this.id,
    required this.name,
    required this.addedAt,
    this.sourceUri,
  });

  final String id;
  String name;
  final int addedAt;
  final String? sourceUri;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'addedAt': addedAt,
    'sourceUri': sourceUri,
  };

  factory LibraryCollection.fromJson(Map<String, dynamic> json) {
    return LibraryCollection(
      id:
          json['id'] as String? ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      name: (json['name'] as String?)?.trim().isNotEmpty == true
          ? (json['name'] as String).trim()
          : 'Carpeta',
      addedAt:
          (json['addedAt'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      sourceUri: (json['sourceUri'] as String?)?.trim(),
    );
  }
}
