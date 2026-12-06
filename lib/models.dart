class Topic {
  Topic({
    required this.id,
    required this.name,
    this.keywords = '',
    this.arabic = '',
  });

  final String id;
  final String name;

  /// Ejaan lain yang diisi mubaligh, dipisah koma.
  final String keywords;

  /// Nama topik dalam huruf Arab, boleh kosong.
  final String arabic;

  factory Topic.fromJson(Map<String, dynamic> j) => Topic(
    id: j['id'],
    name: j['name'],
    keywords: j['keywords'] ?? '',
    arabic: j['arabic'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'keywords': keywords,
    'arabic': arabic,
  };
}

/// Satu dalil: teks Arab, terjemahan, sumber, dan cerita tentang dalil itu.
class Dalil {
  const Dalil({
    this.arabic = '',
    this.translation = '',
    this.source = '',
    this.story = '',
  });

  final String arabic;
  final String translation;
  final String source;

  /// Kisah atau latar cerita yang berkaitan dengan dalil ini.
  final String story;

  bool get isEmpty =>
      arabic.isEmpty && translation.isEmpty && source.isEmpty && story.isEmpty;

  factory Dalil.fromJson(Map<String, dynamic> j) => Dalil(
    arabic: j['arabic'] ?? '',
    translation: j['translation'] ?? '',
    source: j['source'] ?? '',
    story: j['story'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'arabic': arabic,
    'translation': translation,
    'source': source,
    'story': story,
  };
}

class Nasehat {
  Nasehat({
    required this.id,
    required this.topicId,
    required this.title,
    this.dalil = const [],
    this.explanation = '',
    this.context = '',
    this.practice = '',
    this.published = false,
    this.deleted = false,
    this.order = 0,
  });

  final String id;
  final String topicId;
  final String title;
  final List<Dalil> dalil;
  final String explanation;
  final String context;
  final String practice;
  final bool published;
  final bool deleted;

  /// Urutan di dalam topik, mulai dari 1. Nol berarti belum diatur (tulisan lama).
  final int order;

  bool get hasArabic => dalil.any((d) => d.arabic.isNotEmpty);

  /// Teks yang ikut dicari: judul, serta teks Arab, terjemahan, dan cerita semua dalil.
  String get searchText => [
    title,
    for (final d in dalil) ...[d.arabic, d.translation, d.story],
  ].join(' ');

  /// Cuplikan untuk daftar: terjemahan pertama, atau penjelasan.
  String get summary => dalil
      .map((d) => d.translation)
      .firstWhere((t) => t.isNotEmpty, orElse: () => explanation);

  Nasehat copyWith({bool? deleted, int? order}) => Nasehat.fromJson({
    ...toJson(),
    'deleted': deleted ?? this.deleted,
    'order': order ?? this.order,
  });

  factory Nasehat.fromJson(Map<String, dynamic> j) => Nasehat(
    id: j['id'],
    topicId: j['topicId'],
    title: j['title'],
    dalil: _readDalil(j),
    explanation: j['explanation'] ?? '',
    context: j['context'] ?? '',
    practice: j['practice'] ?? '',
    published: j['published'] ?? false,
    deleted: j['deleted'] ?? false,
    order: (j['order'] as num?)?.toInt() ?? 0,
  );

  static List<Dalil> _readDalil(Map<String, dynamic> j) {
    final list = j['dalil'];
    if (list is List) {
      return [
        for (final d in list)
          Dalil.fromJson(Map<String, dynamic>.from(d as Map)),
      ];
    }
    // Tulisan lama menyimpan satu dalil langsung di kolom nasehat.
    final old = Dalil.fromJson(j);
    return old.isEmpty ? const [] : [old];
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'topicId': topicId,
    'title': title,
    'dalil': [for (final d in dalil) d.toJson()],
    'explanation': explanation,
    'context': context,
    'practice': practice,
    'published': published,
    'deleted': deleted,
    'order': order,
  };
}
