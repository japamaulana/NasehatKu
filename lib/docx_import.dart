import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'models.dart';

/// Kesalahan yang pesannya bisa langsung ditampilkan ke mubaligh.
class DocxError implements Exception {
  const DocxError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Satu nasehat hasil bacaan file Word, sebelum disimpan.
class ImportedItem {
  ImportedItem(this.title);

  String title;
  final List<Dalil> dalil = [];
  String explanation = '';
  String context = '';
  String practice = '';

  /// Hal yang perlu diperiksa mubaligh sebelum menerbitkan.
  List<String> get warnings => [
    if (dalil.isEmpty) 'Tidak ada dalil.',
    for (final (i, d) in dalil.indexed) ...[
      if (d.arabic.isEmpty) 'Dalil ${i + 1} tanpa teks Arab.',
      if (d.translation.isEmpty) 'Dalil ${i + 1} belum ada artinya.',
      if (d.source.isEmpty) 'Dalil ${i + 1} belum ada riwayat.',
    ],
  ];

  Nasehat toNasehat({
    required String id,
    required String topicId,
    required int order,
  }) => Nasehat(
    id: id,
    topicId: topicId,
    order: order,
    title: title,
    dalil: List.of(dalil),
    explanation: explanation,
    context: context,
    practice: practice,
  );
}

class DocxImport {
  const DocxImport({
    required this.topicName,
    required this.topicArabic,
    required this.items,
    this.images = 0,
    this.guessedTitles = false,
  });

  /// Kosong jika file tidak menyebut topik.
  final String topicName;
  final String topicArabic;
  final List<ImportedItem> items;

  /// Jumlah gambar di file. Gambar tidak ikut, termasuk teks Arab berbentuk gambar.
  final int images;

  /// File tidak memakai Heading, jadi pembagian judul ditebak dari bentuk baris.
  final bool guessedTitles;
}

/// Tulisan contoh di template NasehatKu. Dibuang jika mubaligh lupa menghapusnya.
const templateHints = [
  'Ketik nama topik di sini',
  'Ketik judul nasehat di sini',
  'Ketik teks Arab di sini',
  'Ketik artinya di sini',
  'Misalnya: HR Bukhari no. 8 atau QS. At-Taubah: 103',
  'Ketik cerita tentang dalil ini (boleh dikosongkan)',
  'Ketik penjelasan di sini',
  'Ketik konteks (boleh dikosongkan)',
  'Ketik yang bisa diamalkan (boleh dikosongkan)',
];

/// Penanda gaya paragraf yang dilewati.
const _skip = -1;

const _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

enum _Field {
  none,
  arabic,
  translation,
  source,
  story,
  explanation,
  context,
  practice,
}

/// Label yang boleh ditulis di awal paragraf, misalnya "Artinya: ...".
const _labels = {
  'topik': _Field.none,
  'judul': _Field.none,
  'arab': _Field.arabic,
  'dalil': _Field.arabic,
  'artinya': _Field.translation,
  'arti': _Field.translation,
  'terjemahan': _Field.translation,
  'terjemah': _Field.translation,
  'riwayat': _Field.source,
  'sumber': _Field.source,
  'cerita': _Field.story,
  'kisah': _Field.story,
  'penjelasan': _Field.explanation,
  'keterangan': _Field.explanation,
  'konteks': _Field.context,
  'rujukan': _Field.context,
  'contoh': _Field.practice,
  'amalan': _Field.practice,
  'yang bisa diamalkan': _Field.practice,
};

final _labelPattern = RegExp(
  '^(${_labels.keys.join('|')})\\s*:\\s*',
  caseSensitive: false,
);

const _arabicBlock = '؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿';
const _marks = 'ً-ٰٟ';

final _arabicLetter = RegExp('[ء-يٱ-ۓۺ-ۿݐ-ݿﭐ-﷿ﹰ-﻿]');
final _latinLetter = RegExp('[A-Za-z]');

/// Rangkaian huruf Arab beserta harakat dan spasi di antaranya.
final _arabicRun = RegExp('[$_arabicBlock][$_arabicBlock\\s]*');

/// "رواه" boleh berharakat, misalnya رَوَاهُ.
final _rawahu = RegExp(
  [
    'رواه',
    'أخرجه',
    'اخرجه',
  ].map((w) => w.split('').join('[$_marks]*')).join('|'),
);

/// Baris riwayat: "HR Bukhari", "(QS. Al-Baqarah: 43)", "[HR Muslim no. 5]".
final _sourceLine = RegExp(
  r'''^[\s\[\(“"'.]*(H\.?\s?R\b|Q\.?\s?S\b|Al[- ]?Qur'?an\b|Surat\b|Surah\b|Riwayat\b|Diriwayatkan\b|Muttafaq\b)''',
  caseSensitive: false,
);

/// Riwayat di ujung terjemahan: "... Ramadhan”. [HR Bukhari, no. 8]".
final _trailingSource = RegExp(
  r'''[\[\(]\s*((?:H\.?\s?R|Q\.?\s?S)\b[^\]\)]{0,120})[\]\)]\s*[.,]?\s*$''',
  caseSensitive: false,
);

/// Paragraf dalil: hampir seluruhnya huruf Arab. "Zakat الزكاة" bukan dalil.
bool _isArabic(String text) {
  final arabic = _arabicLetter.allMatches(text).length;
  return arabic >= 2 && _latinLetter.allMatches(text).length * 5 <= arabic;
}

bool _allCaps(String text) {
  final letters = _latinLetter.allMatches(text).map((m) => m.group(0)!).join();
  return letters.length >= 3 && letters == letters.toUpperCase();
}

final _endPunctuation = RegExp(r'''[.,;:!?”"’)\]]$''');

String _clean(String text) => text
    .replaceAll(RegExp(r'[ \t ]+'), ' ')
    .replaceAll(RegExp(r' *\n *'), '\n')
    .trim();

String _stripBrackets(String text) {
  var t = text.trim();
  while (t.length > 1 &&
      ((t.startsWith('(') && t.endsWith(')')) ||
          (t.startsWith('[') && t.endsWith(']')))) {
    t = t.substring(1, t.length - 1).trim();
  }
  return t.replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
}

String _join(String a, String b) => a.isEmpty ? b : '$a\n$b';

class _Paragraph {
  const _Paragraph(
    this.text, {
    this.heading = 0,
    this.table = false,
    this.bold = false,
    this.guess = false,
  });

  final String text;

  /// 1 untuk Title/Heading 1, 2 untuk Heading 2, 0 untuk teks biasa.
  final int heading;

  /// Baris tabel tidak pernah dianggap bagian dari dalil.
  final bool table;

  /// Seluruh paragraf ditebalkan.
  final bool bold;

  /// Judul yang ditebak hanya dari bentuknya (pendek, tanpa tanda baca akhir).
  final bool guess;

  _Paragraph asTitle(int level, {bool guess = false}) =>
      _Paragraph(text, heading: level, bold: bold, guess: guess);
}

/// File tanpa Heading: judul ditebak dari baris pendek yang ditebalkan atau
/// berhuruf kapital. Jika tidak ada sama sekali, dari baris pendek tanpa
/// tanda baca di akhir.
List<_Paragraph> _guessTitles(List<_Paragraph> list) {
  if (list.any((p) => p.heading > 0)) return list;
  bool candidate(_Paragraph p) =>
      !p.table &&
      !p.text.contains('\n') &&
      p.text.length <= 60 &&
      p.text.split(' ').length <= 10 &&
      !_isArabic(p.text) &&
      !_labelPattern.hasMatch(p.text) &&
      !_sourceLine.hasMatch(p.text) &&
      !_endPunctuation.hasMatch(p.text);
  bool strong(_Paragraph p) => candidate(p) && (p.bold || _allCaps(p.text));
  final weak = !list.any(strong);
  final out = [
    for (final p in list)
      (weak ? candidate(p) : strong(p)) ? p.asTitle(2, guess: weak) : p,
  ];
  // Dua judul berturut-turut di paling atas: yang pertama menjadi topik.
  if (out.length > 1 && out[0].heading == 2 && out[1].heading == 2) {
    out[0] = out[0].asTitle(1);
  }
  return out;
}

/// Semua isi paragraf yang berteks ditebalkan.
bool _allBold(XmlElement paragraph) {
  final runs = paragraph
      .findAllElements('r', namespaceUri: _w)
      .where(
        (r) => r
            .findElements('t', namespaceUri: _w)
            .any((t) => t.innerText.trim().isNotEmpty),
      )
      .toList();
  return runs.isNotEmpty &&
      runs.every((r) {
        final b = r
            .getElement('rPr', namespaceUri: _w)
            ?.getElement('b', namespaceUri: _w);
        final v = b?.getAttribute('val', namespaceUri: _w);
        return b != null && v != '0' && v != 'false';
      });
}

/// Membaca file .docx dan memecahnya menjadi topik, nasehat, dan dalil.
/// Semua diproses di perangkat; file tidak dikirim ke mana pun.
DocxImport readDocx(Uint8List bytes, {String fileName = ''}) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const DocxError(
      'File ini bukan file Word (.docx). Jika berupa .doc lama, buka di Word '
      'lalu simpan ulang sebagai .docx.',
    );
  }
  final document = archive.findFile('word/document.xml');
  if (document == null) {
    throw const DocxError('File ini bukan file Word (.docx) yang valid.');
  }
  final styles = archive.findFile('word/styles.xml');
  final XmlDocument xml;
  Map<String, int> headings = const {};
  try {
    xml = XmlDocument.parse(_utf8(document.content));
    if (styles != null) {
      headings = _headingStyles(XmlDocument.parse(_utf8(styles.content)));
    }
  } on XmlException {
    throw const DocxError('Isi file Word ini rusak dan tidak bisa dibaca.');
  }
  final images =
      xml.findAllElements('drawing', namespaceUri: _w).length +
      xml.findAllElements('pict', namespaceUri: _w).length;
  // Isian template yang belum diisi masih berupa tulisan contoh: dibuang.
  for (final sdt in xml.findAllElements('sdt', namespaceUri: _w).toList()) {
    final placeholder = sdt
        .getElement('sdtPr', namespaceUri: _w)
        ?.getElement('showingPlcHdr', namespaceUri: _w);
    if (placeholder != null) sdt.remove();
  }
  final paragraphs = _paragraphs(xml, headings);
  if (paragraphs.isEmpty) {
    throw DocxError(
      images > 0
          ? 'File Word ini hanya berisi gambar. Teks di dalam gambar tidak bisa dibaca.'
          : 'File Word ini kosong.',
    );
  }
  final usesHeadings = paragraphs.any((p) => p.heading > 0);
  final result = _Reader(fileName, images).read(_guessTitles(paragraphs));
  return DocxImport(
    topicName: result.topicName,
    topicArabic: result.topicArabic,
    items: result.items,
    images: images,
    guessedTitles: !usesHeadings && result.items.length > 1,
  );
}

String _utf8(Uint8List bytes) => utf8.decode(bytes, allowMalformed: true);

/// Nama gaya di styles.xml selalu berbahasa Inggris ("heading 1"), apa pun bahasa Word-nya.
Map<String, int> _headingStyles(XmlDocument styles) {
  final result = <String, int>{};
  for (final style in styles.findAllElements('style', namespaceUri: _w)) {
    final id = style.getAttribute('styleId', namespaceUri: _w);
    final name = style
        .getElement('name', namespaceUri: _w)
        ?.getAttribute('val', namespaceUri: _w)
        ?.toLowerCase();
    if (id == null || name == null) continue;
    if (name == 'title' || name == 'heading 1') result[id] = 1;
    // Kotak petunjuk di template NasehatKu tidak ikut terbaca.
    if (name == 'petunjuk') result[id] = _skip;
    if (name == 'heading 2') result[id] = 2;
  }
  return result;
}

List<_Paragraph> _paragraphs(XmlDocument xml, Map<String, int> headings) {
  final body = xml.findAllElements('body', namespaceUri: _w).firstOrNull;
  if (body == null) return const [];
  final result = <_Paragraph>[];
  for (final node in _blocks(body)) {
    if (node.name.local == 'p') {
      final style = node
          .getElement('pPr', namespaceUri: _w)
          ?.getElement('pStyle', namespaceUri: _w)
          ?.getAttribute('val', namespaceUri: _w);
      final heading = headings[style] ?? 0;
      if (heading == _skip) continue;
      var raw = _text(node);
      for (final hint in templateHints) {
        raw = raw.replaceAll(hint, '');
      }
      final text = _clean(raw);
      if (text.isEmpty) continue;
      result.add(_Paragraph(text, heading: heading, bold: _allBold(node)));
    } else if (node.name.local == 'tbl') {
      // Tabel diratakan menjadi baris teks: "kolom 1 | kolom 2 | ...".
      for (final row in node.findAllElements('tr', namespaceUri: _w)) {
        final cells = [
          for (final cell in row.findElements('tc', namespaceUri: _w))
            _clean(_text(cell).replaceAll('\n', ' ')),
        ].where((c) => c.isNotEmpty);
        if (cells.isNotEmpty) {
          result.add(_Paragraph(cells.join(' | '), table: true));
        }
      }
    }
  }
  return result;
}

/// Paragraf dan tabel sesuai urutan, termasuk yang ada di dalam content control.
Iterable<XmlElement> _blocks(XmlElement parent) sync* {
  for (final node in parent.childElements) {
    if (node.name.local == 'sdt') {
      final content = node.getElement('sdtContent', namespaceUri: _w);
      if (content != null) yield* _blocks(content);
    } else if (node.name.local == 'p' || node.name.local == 'tbl') {
      yield node;
    }
  }
}

/// Teks satu paragraf atau sel, sesuai urutan ketikan.
String _text(XmlElement element) {
  final out = StringBuffer();
  for (final node in element.descendantElements) {
    if (node.namespaceUri != _w) continue;
    switch (node.name.local) {
      case 't':
        out.write(node.innerText);
      case 'tab':
        out.write(' ');
      case 'br' || 'cr':
        out.write('\n');
      case 'p':
        // Paragraf di dalam sel tabel atau kotak teks.
        if (out.isNotEmpty) out.write('\n');
    }
  }
  return out.toString();
}

class _Reader {
  _Reader(this.fileName, this.images);

  final String fileName;
  final int images;
  String topicName = '';
  String topicArabic = '';
  final items = <ImportedItem>[];
  ImportedItem? item;

  /// Isi dalil yang sedang dibaca.
  String arabic = '', translation = '', source = '', story = '';
  bool hasDalil = false;

  /// Paragraf sebelumnya teks Arab, jadi teks Arab berikutnya masih dalil yang sama.
  bool previousArabic = false;
  _Field field = _Field.none;

  DocxImport read(List<_Paragraph> paragraphs) {
    for (final p in paragraphs) {
      _paragraph(p);
    }
    _closeItem();
    final fallback = topicName.isNotEmpty
        ? topicName
        : fileName.replaceAll(RegExp(r'\.docx$', caseSensitive: false), '');
    for (final i in items.where((i) => i.title.isEmpty)) {
      i.title = fallback;
    }
    return DocxImport(
      topicName: topicName,
      topicArabic: topicArabic,
      items: items
          .where(
            (i) =>
                i.dalil.isNotEmpty ||
                i.explanation.isNotEmpty ||
                i.context.isNotEmpty ||
                i.practice.isNotEmpty,
          )
          .toList(),
      images: images,
    );
  }

  void _paragraph(_Paragraph p) {
    final afterArabic = previousArabic;
    previousArabic = false;
    var text = p.text;
    final label = _labelPattern.firstMatch(text);
    final name = label?.group(1)!.toLowerCase();
    final rest = label == null ? text : text.substring(label.end).trim();

    // Baris pendek tepat sesudah teks Arab lebih mungkin artinya daripada judul.
    if (p.guess &&
        p.heading == 2 &&
        hasDalil &&
        translation.isEmpty &&
        source.isEmpty) {
      _latinParagraph(text);
      return;
    }
    // Baris pendek tepat sesudah judul, misalnya "Dalam al hadits diterangkan",
    // adalah pengantar, bukan judul baru.
    final current = item;
    if (p.guess &&
        p.heading == 2 &&
        current != null &&
        !hasDalil &&
        current.dalil.isEmpty &&
        current.explanation.isEmpty) {
      field = _Field.explanation;
      _put(field, text);
      return;
    }

    if (name == 'topik' || (p.heading == 1 && topicName.isEmpty)) {
      _setTopic(rest);
      return;
    }
    if (name == 'judul' || p.heading > 0) {
      _closeItem();
      item = ImportedItem(rest);
      return;
    }

    if (label != null) {
      field = _labels[name]!;
      if (field == _Field.arabic) {
        _startDalil();
        previousArabic = true;
      }
      // "Artinya:" kedua kali berarti dalil berikutnya, walau teks Arabnya kosong.
      final filled = switch (field) {
        _Field.translation => translation.isNotEmpty,
        _Field.source => source.isNotEmpty,
        _Field.story => story.isNotEmpty,
        _ => false,
      };
      if ((!hasDalil || filled) &&
          (field == _Field.translation ||
              field == _Field.source ||
              field == _Field.story)) {
        _startDalil();
      }
      if (rest.isNotEmpty) _put(field, rest);
      return;
    }

    if (p.table) {
      if (field != _Field.context && field != _Field.practice) {
        field = _Field.explanation;
      }
      _put(field, text);
    } else if (_isArabic(text)) {
      _arabicParagraph(text, afterArabic: afterArabic);
    } else {
      _latinParagraph(text);
    }
  }

  void _arabicParagraph(String text, {required bool afterArabic}) {
    // Baris riwayat berbahasa Arab, misalnya "رواه البخاري".
    if (hasDalil && source.isEmpty && _rawahu.matchAsPrefix(text) != null) {
      source = text;
      field = _Field.source;
      return;
    }
    final continuing =
        afterArabic && hasDalil && translation.isEmpty && source.isEmpty;
    if (!continuing) _startDalil();
    // "... رَمَضَانَ رواه البخاري": riwayat di ujung teks Arab dipisahkan.
    final tail = _rawahu.allMatches(text).lastOrNull;
    if (tail != null && tail.start > 0 && text.length - tail.start <= 80) {
      if (source.isEmpty) source = text.substring(tail.start).trim();
      text = text.substring(0, tail.start).trim();
    }
    arabic = _join(arabic, text);
    field = _Field.arabic;
    previousArabic = true;
  }

  void _latinParagraph(String text) {
    if (hasDalil &&
        source.isEmpty &&
        text.length <= 120 &&
        _sourceLine.hasMatch(text)) {
      source = _stripBrackets(text);
      field = _Field.source;
      return;
    }
    switch (field) {
      case _Field.arabic || _Field.translation when hasDalil:
        final tail = _trailingSource.firstMatch(text);
        if (tail != null) {
          // Riwayat Latin ("HR Bukhari, no. 8") lebih lengkap daripada "رواه البخاري".
          if (source.isEmpty || _isArabic(source)) {
            source = _stripBrackets(tail.group(1)!);
          }
          text = text.substring(0, tail.start).trim();
        }
        if (text.isNotEmpty) translation = _join(translation, text);
        field = _Field.translation;
      case _Field.story when hasDalil:
        story = _join(story, text);
      case _Field.context || _Field.practice:
        _put(field, text);
      default:
        // Setelah riwayat, atau sebelum ada dalil: dianggap penjelasan.
        field = _Field.explanation;
        _put(field, text);
    }
  }

  void _put(_Field target, String text) {
    final i = _item();
    switch (target) {
      case _Field.arabic:
        arabic = _join(arabic, text);
      case _Field.translation:
        translation = _join(translation, text);
      case _Field.source:
        source = _join(source, _stripBrackets(text));
      case _Field.story:
        story = _join(story, text);
      case _Field.explanation || _Field.none:
        i.explanation = _join(i.explanation, text);
      case _Field.context:
        i.context = _join(i.context, text);
      case _Field.practice:
        i.practice = _join(i.practice, text);
    }
  }

  void _setTopic(String text) {
    // "Zakat الزكاة": bagian Arab menjadi nama Arab topik.
    final arabicName = _clean(
      _arabicRun.allMatches(text).map((m) => m.group(0)!).join(' '),
    );
    final latin = _clean(text.replaceAll(_arabicRun, ' '))
        .replaceAll(RegExp(r'^[\s\-–/,|]+|[\s\-–/,|]+$'), '');
    topicName = latin.isEmpty ? arabicName : latin;
    topicArabic = latin.isEmpty ? '' : arabicName;
  }

  ImportedItem _item() => item ??= ImportedItem('');

  void _startDalil() {
    _closeDalil();
    _item();
    hasDalil = true;
  }

  void _closeDalil() {
    if (hasDalil) {
      final d = Dalil(
        arabic: arabic,
        translation: translation,
        source: source,
        story: story,
      );
      if (!d.isEmpty) item!.dalil.add(d);
    }
    arabic = translation = source = story = '';
    hasDalil = false;
  }

  void _closeItem() {
    _closeDalil();
    if (item != null) items.add(item!);
    item = null;
    field = _Field.none;
  }
}
