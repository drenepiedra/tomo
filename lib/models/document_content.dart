enum DocBlockType {
  paragraph,
  heading1,
  heading2,
  heading3,
  quote,
  listItem,
  image,
}

class DocBlock {
  const DocBlock({
    required this.type,
    this.text = '',
    this.imagePath,
    this.bold = false,
    this.italic = false,
  });

  final DocBlockType type;
  final String text;
  final String? imagePath;
  final bool bold;
  final bool italic;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': type.name,
    'text': text,
    'image': imagePath,
    'bold': bold,
    'italic': italic,
  };

  factory DocBlock.fromMap(Map<dynamic, dynamic> map) {
    final Map<String, dynamic> json = Map<String, dynamic>.from(map);
    final String typeName = json['type'] as String? ?? 'paragraph';
    return DocBlock(
      type: DocBlockType.values.firstWhere(
        (DocBlockType value) => value.name == typeName,
        orElse: () => DocBlockType.paragraph,
      ),
      text: json['text'] as String? ?? '',
      imagePath: json['image'] as String?,
      bold: json['bold'] == true,
      italic: json['italic'] == true,
    );
  }
}

class Chapter {
  const Chapter({required this.title, required this.blocks});

  final String title;
  final List<DocBlock> blocks;
}

class DocumentContent {
  const DocumentContent({
    required this.chapters,
    this.title,
    this.author,
    this.coverPath,
  });

  final List<Chapter> chapters;
  final String? title;
  final String? author;
  final String? coverPath;
}
