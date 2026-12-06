import 'dart:convert';
import 'dart:typed_data';

import 'package:aplikasi_nasehat/docx_import.dart';
import 'package:aplikasi_nasehat/import_page.dart';
import 'package:aplikasi_nasehat/store.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show MemoryBackend;

const _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

String p(String text, {String? style}) =>
    '<w:p>${style == null ? '' : '<w:pPr><w:pStyle w:val="$style"/></w:pPr>'}'
    '<w:r><w:t xml:space="preserve">$text</w:t></w:r></w:p>';

String table(List<List<String>> rows) =>
    '<w:tbl>${rows.map((r) => '<w:tr>${r.map((c) => '<w:tc>${p(c)}</w:tc>').join()}</w:tr>').join()}</w:tbl>';

/// File .docx kecil buatan tes. Gaya "Judul1"/"Judul2" meniru Word berbahasa Indonesia.
Uint8List docx(List<String> body) {
  final archive = Archive()
    ..add(
      ArchiveFile.string(
        'word/document.xml',
        '<w:document xmlns:w="$_w"><w:body>${body.join()}</w:body></w:document>',
      ),
    )
    ..add(
      ArchiveFile.string(
        'word/styles.xml',
        '<w:styles xmlns:w="$_w">'
            '<w:style w:styleId="Judul1"><w:name w:val="heading 1"/></w:style>'
            '<w:style w:styleId="Judul2"><w:name w:val="heading 2"/></w:style>'
            '<w:style w:styleId="Petunjuk"><w:name w:val="Petunjuk"/></w:style>'
            '</w:styles>',
      ),
    );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

const bukhari = 'بُنِيَ الْإِسْلَامُ عَلَى خَمْسٍ';
const baqarah = 'وَأَقِيمُوا الصَّلَاةَ وَآتُوا الزَّكَاةَ';

final sample = docx([
  p('Zakat الزكاة', style: 'Judul1'),
  p('Kewajiban Zakat', style: 'Judul2'),
  p('$bukhari رواه البخاري'),
  p('Islam dibangun di atas lima. [HR Bukhari, no. 8]'),
  p(baqarah),
  p('Dan dirikanlah shalat, tunaikanlah zakat.'),
  p('(QS. Al-Baqarah: 43)'),
  p('Zakat adalah rukun Islam.'),
  p('Zakat Emas', style: 'Judul2'),
  p('Contoh: Nishob emas.'),
  table([
    ['Karat', 'Nishob'],
    ['24', '85 gram'],
  ]),
  p('Rujukan: Teks Agustus 2016 NB No. 2'),
]);

void main() {
  test('judul, dalil, artinya, dan riwayat dipisahkan sesuai urutan', () {
    final r = readDocx(sample);
    expect(r.topicName, 'Zakat');
    expect(r.topicArabic, 'الزكاة');
    expect(r.items.map((i) => i.title), ['Kewajiban Zakat', 'Zakat Emas']);

    final first = r.items.first;
    expect(first.dalil, hasLength(2));
    // Teks Arab disalin persis, lengkap dengan harakat.
    expect(first.dalil[0].arabic, bukhari);
    expect(first.dalil[0].translation, 'Islam dibangun di atas lima.');
    expect(first.dalil[0].source, 'HR Bukhari, no. 8');
    expect(first.dalil[1].arabic, baqarah);
    expect(first.dalil[1].source, 'QS. Al-Baqarah: 43');
    expect(first.explanation, 'Zakat adalah rukun Islam.');
    expect(first.warnings, isEmpty);

    final gold = r.items.last;
    expect(gold.dalil, isEmpty);
    expect(gold.practice, 'Nishob emas.\nKarat | Nishob\n24 | 85 gram');
    expect(gold.context, 'Teks Agustus 2016 NB No. 2');
    expect(gold.warnings, ['Tidak ada dalil.']);
  });

  test('label di awal paragraf mengisi kolom yang disebut', () {
    final r = readDocx(
      docx([
        p('Judul: Sabar'),
        p('Arab: $baqarah'),
        p('Artinya: Arti dalil'),
        p('Riwayat: HR Muslim'),
        p('Cerita: Kisah dalil'),
        p('Penjelasan: Penjelasan mubaligh'),
      ]),
      fileName: 'sabar.docx',
    );
    final item = r.items.single;
    expect(item.title, 'Sabar');
    expect(item.dalil.single.translation, 'Arti dalil');
    expect(item.dalil.single.source, 'HR Muslim');
    expect(item.dalil.single.story, 'Kisah dalil');
    expect(item.explanation, 'Penjelasan mubaligh');
  });

  test('tanpa judul, nama topik atau nama file dipakai sebagai judul', () {
    final r = readDocx(
      docx([p(baqarah), p('Arti')]),
      fileName: 'Shodaqoh.docx',
    );
    expect(r.items.single.title, 'Shodaqoh');
    expect(r.items.single.warnings, ['Dalil 1 belum ada riwayat.']);
  });

  test('tanpa Heading, judul dikenali dari huruf tebal', () {
    String bold(String text) =>
        '<w:p><w:r><w:rPr><w:b/></w:rPr><w:t>$text</w:t></w:r></w:p>';
    final r = readDocx(
      docx([
        bold('ZAKAT الزكاة'),
        bold('Kewajiban Zakat'),
        p(baqarah),
        p('Dan dirikanlah shalat'),
        p('(QS. Al-Baqarah: 43)'),
        bold('Zakat Fithrah'),
        p(bukhari),
        p('Arti hadits.'),
      ]),
    );
    expect(r.topicName, 'ZAKAT');
    expect(r.topicArabic, 'الزكاة');
    expect(r.items.map((i) => i.title), ['Kewajiban Zakat', 'Zakat Fithrah']);
    // "Dan dirikanlah shalat" pendek tanpa titik, tapi tidak tebal: tetap artinya.
    expect(r.items.first.dalil.single.translation, 'Dan dirikanlah shalat');
    expect(r.guessedTitles, isTrue);
  });

  test('teks polos tanpa format pun tetap terpecah per judul', () {
    final r = readDocx(
      docx([
        p('Zakat الزكاة'),
        p('Kewajiban Zakat'),
        p(baqarah),
        p('Dan dirikanlah shalat, tunaikanlah zakat.'),
        p('(QS. Al-Baqarah: 43)'),
        p('Zakat Fithrah'),
        p('Dalam al hadits diterangkan'),
        p(bukhari),
        p('Arti hadits.'),
        p('HR Bukhari'),
      ]),
    );
    expect(r.topicName, 'Zakat');
    expect(r.items.map((i) => i.title), ['Kewajiban Zakat', 'Zakat Fithrah']);
    final fithrah = r.items.last;
    expect(fithrah.explanation, 'Dalam al hadits diterangkan');
    expect(fithrah.dalil.single.source, 'HR Bukhari');
  });

  test('template: petunjuk dan isian yang belum diisi diabaikan', () {
    String empty(String hint) =>
        '<w:sdt><w:sdtPr><w:showingPlcHdr/></w:sdtPr><w:sdtContent>'
        '<w:r><w:t>$hint</w:t></w:r></w:sdtContent></w:sdt>';
    String labeled(String label, String content) =>
        '<w:p><w:r><w:t xml:space="preserve">$label: </w:t></w:r>$content</w:p>';
    final r = readDocx(
      docx([
        p('PETUNJUK · tidak ikut terbaca', style: 'Petunjuk'),
        p('Sabar', style: 'Judul1'),
        p('Keutamaan sabar', style: 'Judul2'),
        p('Dalil 1', style: 'Petunjuk'),
        p(baqarah),
        labeled('Artinya', '<w:r><w:t>Arti pertama.</w:t></w:r>'),
        labeled('Riwayat', '<w:r><w:t>QS. Al-Baqarah: 43</w:t></w:r>'),
        labeled(
          'Cerita',
          empty('Ketik cerita tentang dalil ini (boleh dikosongkan)'),
        ),
        p('Dalil 2', style: 'Petunjuk'),
        // Teks Arab dalil kedua dikosongkan; artinya tetap dalil tersendiri.
        '<w:p>${empty('Ketik teks Arab di sini')}</w:p>',
        labeled('Artinya', '<w:r><w:t>Arti kedua.</w:t></w:r>'),
        // Tulisan contoh yang lupa dihapus (content control hilang) tetap dibuang.
        labeled(
          'Riwayat',
          '<w:r><w:t>Misalnya: HR Bukhari no. 8 atau QS. At-Taubah: 103</w:t></w:r>',
        ),
        labeled('Penjelasan', empty('Ketik penjelasan di sini')),
      ]),
    );
    expect(r.topicName, 'Sabar');
    final item = r.items.single;
    expect(item.title, 'Keutamaan sabar');
    expect(item.dalil.map((d) => d.translation), [
      'Arti pertama.',
      'Arti kedua.',
    ]);
    expect(item.dalil.first.story, isEmpty);
    expect(item.dalil.last.source, isEmpty);
    expect(item.explanation, isEmpty);
  });

  test('dua teks Arab yang dipisah baris lain adalah dua dalil', () {
    final r = readDocx(
      docx([p(baqarah), p('Riwayat:'), p(bukhari)]),
      fileName: 'x.docx',
    );
    expect(r.items.single.dalil.map((d) => d.arabic), [baqarah, bukhari]);
  });

  test('file yang bukan Word memberi pesan yang jelas', () {
    expect(
      () => readDocx(Uint8List.fromList(utf8.encode('%PDF-1.7'))),
      throwsA(isA<DocxError>()),
    );
    expect(
      () => readDocx(docx([])),
      throwsA(
        isA<DocxError>().having((e) => e.message, 'pesan', contains('kosong')),
      ),
    );
  });

  testWidgets('file Word tersimpan sebagai draf di topik baru', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final backend = MemoryBackend();
    final store = Store(backend, await SharedPreferences.getInstance());
    await store.signIn('mubaligh@contoh.id', 'benar');
    await tester.pump();

    var file = (name: 'materi.pdf', bytes: Uint8List(0));
    await tester.pumpWidget(
      MaterialApp(
        home: ImportPage(store: store, pick: () async => file),
      ),
    );
    await tester.tap(find.text('Pilih file Word (.docx)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('PDF belum bisa dibaca'), findsOneWidget);

    file = (name: 'zakat.docx', bytes: sample);
    await tester.tap(find.text('Pilih file Word (.docx)'));
    await tester.pumpAndSettle();
    expect(find.text('Ditemukan 2 nasehat'.toUpperCase()), findsOneWidget);
    expect(find.text('Topik baru akan dibuat.'), findsOneWidget);

    // Hanya nasehat pertama yang disimpan.
    await tester.tap(find.text('Zakat Emas'));
    await tester.pump();
    await tester.tap(find.text('Simpan 1 sebagai draf'));
    await tester.pumpAndSettle();

    expect(store.topics.single.name, 'Zakat');
    expect(store.topics.single.arabic, 'الزكاة');
    final saved = store.written.single;
    expect(saved.title, 'Kewajiban Zakat');
    expect(saved.published, isFalse);
    expect(saved.dalil.first.arabic, bukhari);
    expect(saved.order, 1);
    expect(find.textContaining('1 draf tersimpan'), findsOneWidget);
  });
}
