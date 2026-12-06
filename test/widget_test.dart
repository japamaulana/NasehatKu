import 'dart:async';

import 'package:aplikasi_nasehat/backend.dart';
import 'package:aplikasi_nasehat/main.dart';
import 'package:aplikasi_nasehat/models.dart';
import 'package:aplikasi_nasehat/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tiruan Firebase di memori. Aturan keamanan tidak diuji di sini.
class MemoryBackend implements Backend {
  final topicMap = <String, Topic>{};
  final itemMap = <String, Nasehat>{};
  Account current = const Account(Role.signedOut);
  bool rejectWrites = false;

  /// Jika diisi, tulisan menunggu ini dulu, seperti jaringan yang lambat.
  Future<void>? hold;
  final feed = <String, (DateTime, Change)>{};
  int delivered = 0;
  var _clock = DateTime(2026);

  void _log(Change change) {
    _clock = _clock.add(const Duration(hours: 1));
    feed[change.key] = (_clock, change);
  }

  final _changes = StreamController<void>.broadcast(sync: true);

  Stream<T> _watch<T>(T Function() read) => Stream.multi((out) {
    out.add(read());
    final sub = _changes.stream.listen((_) => out.add(read()));
    out.onCancel = sub.cancel;
  });

  @override
  Stream<ChangeBatch> changes(DateTime? since) => _watch(() {
    final entries = feed.values
        .where((e) => since == null || e.$1.isAfter(since))
        .toList();
    delivered = entries.length;
    return ChangeBatch(
      [for (final e in entries) e.$2],
      cursor: entries.isEmpty ? null : _clock,
      confirmed: true,
    );
  });

  @override
  Stream<List<Topic>> allTopics() => _watch(() => topicMap.values.toList());

  @override
  Stream<List<Nasehat>> allItems() => _watch(() => itemMap.values.toList());

  @override
  Future<void> ensureFeed() async {}

  @override
  Stream<Account> account() => _watch(() => current);

  @override
  Future<String?> signIn(String email, String password) async {
    if (password != 'benar') return 'Email atau kata sandi salah.';
    current = Account(Role.teacher, uid: 'u', email: email);
    _changes.add(null);
    return null;
  }

  @override
  Future<void> signOut() async {
    current = const Account(Role.signedOut);
    _changes.add(null);
  }

  Future<void> _apply(void Function() change) async {
    if (hold != null) await hold;
    if (rejectWrites) throw StateError('ditolak');
    change();
    _changes.add(null);
  }

  @override
  Future<void> setTopic(Topic topic) => _apply(() {
    topicMap[topic.id] = topic;
    _log(Change.ofTopic(topic));
  });

  @override
  Future<void> deleteTopic(String id) => _apply(() {
    topicMap.remove(id);
    _log(Change(Change.topic, id, null));
  });

  @override
  Future<void> setItems(List<Nasehat> items) => _apply(() {
    for (final n in items) {
      itemMap[n.id] = n;
      _log(Change.ofItem(n));
    }
  });

  @override
  Future<void> setItem(Nasehat n) => _apply(() {
    itemMap[n.id] = n;
    _log(Change.ofItem(n));
  });
}

Future<Store> newStore(MemoryBackend backend) async {
  final store = Store(backend, await SharedPreferences.getInstance());
  await pumpEventQueue();
  return store;
}

Future<Store> seeded({bool published = true}) async {
  final backend = MemoryBackend();
  await backend.setTopic(Topic(id: 't', name: 'Shodaqoh', keywords: 'sedekah'));
  await backend.setItem(
    Nasehat(
      id: 'n',
      topicId: 't',
      title: 'Judul uji',
      dalil: const [Dalil(arabic: 'صَدَقَةٌ')],
      published: published,
    ),
  );
  return newStore(backend);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('pencarian mengenali ejaan lain dan Arab tanpa harakat', () async {
    final store = await seeded();
    expect(store.search('sedekah'), hasLength(1));
    expect(store.search('صدقة'), hasLength(1));
    expect(store.search('zakat'), isEmpty);
  });

  test(
    'pembaca tidak melihat draf, mubaligh melihatnya setelah masuk',
    () async {
      final store = await seeded(published: false);
      expect(store.written, isEmpty);
      await store.signIn('mubaligh@contoh.id', 'benar');
      await pumpEventQueue();
      expect(store.written, hasLength(1));
      expect(store.published, isEmpty);
    },
  );

  test('angka Arab tidak ikut terbuang saat mencari', () {
    expect(normalize('صَدَقَةٌ'), 'صدقة');
    expect(normalize('ayat ٢٥'), 'ayat ٢٥');
  });

  testWidgets('penolakan yang datang belakangan tetap diberitahukan', (
    tester,
  ) async {
    final backend = MemoryBackend();
    final store = Store(backend, await SharedPreferences.getInstance());
    final slow = Completer<void>();
    backend.hold = slow.future;
    String? lateError;
    store.onLateError = (message) => lateError = message;

    String? result = 'belum selesai';
    store.saveTopic(Topic(id: 't', name: 'Zakat')).then((r) => result = r);
    await tester.pump(const Duration(seconds: 5));
    // Dianggap terantre, form boleh ditutup.
    expect(result, isNull);
    expect(lateError, isNull);

    backend.rejectWrites = true;
    slow.complete();
    await tester.pump();
    expect(lateError, isNotNull);
  });

  test('penyimpanan yang ditolak menghasilkan pesan', () async {
    final backend = MemoryBackend()..rejectWrites = true;
    final store = await newStore(backend);
    expect(await store.saveTopic(Topic(id: 't', name: 'Zakat')), isNotNull);
  });

  test('favorit dan salinan tetap ada saat dibuka lagi tanpa server', () async {
    final store = await seeded();
    await store.toggleFavorite('n');
    final offline = await newStore(MemoryBackend());
    expect(offline.favorites.single.title, 'Judul uji');
    expect(offline.search('sedekah'), hasLength(1));
  });

  test('dibuka lagi hanya mengambil yang berubah', () async {
    final backend = MemoryBackend();
    await backend.setTopic(Topic(id: 't', name: 'Haji'));
    for (final id in ['1', '2', '3']) {
      await backend.setItem(
        Nasehat(id: id, topicId: 't', title: 'Poin $id', published: true),
      );
    }
    final first = await newStore(backend);
    expect(backend.delivered, 4);
    first.dispose();

    final again = await newStore(backend);
    expect(backend.delivered, 0);
    expect(again.published, hasLength(3));
    again.dispose();

    // Satu ditarik jadi draf: hanya itu yang diambil, tanpa isinya.
    await backend.setItem(Nasehat(id: '2', topicId: 't', title: 'Rahasia'));
    final after = await newStore(backend);
    expect(backend.delivered, 1);
    expect(backend.feed['nasehat_2']!.$2.data, isNull);
    expect(after.published.map((n) => n.id), ['1', '3']);
  });

  test('tulisan lama dengan satu dalil tetap terbaca', () {
    final n = Nasehat.fromJson({
      'id': 'x',
      'topicId': 't',
      'title': 'Lama',
      'arabic': 'نص',
      'translation': 'Arti',
      'source': 'HR. Muslim',
      'author': 'Seseorang',
    });
    expect(n.dalil.single.translation, 'Arti');
    expect(n.toJson().containsKey('author'), isFalse);
    expect(Nasehat.fromJson(n.toJson()).dalil.single.source, 'HR. Muslim');
    expect(n.dalil.single.story, isEmpty);
    const withStory = Dalil(story: 'Kisah');
    expect(withStory.isEmpty, isFalse);
    expect(Dalil.fromJson(withStory.toJson()).story, 'Kisah');
  });

  test('terakhir dibaca tersimpan di perangkat', () async {
    final store = await seeded();
    expect(store.lastRead, isNull);
    await store.markRead('n');
    expect((await newStore(MemoryBackend())).lastRead?.id, 'n');
  });

  test('urutan nasehat bisa diatur dan sama untuk mubaligh dan pembaca', () async {
    final backend = MemoryBackend();
    await backend.setTopic(Topic(id: 't', name: 'Zakat'));
    for (final (id, title, order) in [
      ('a', 'Zakat Fithrah', 2),
      ('b', 'Kewajiban Zakat', 1),
      ('c', 'Amil', 3),
      ('d', 'Tulisan lama', 0),
    ]) {
      await backend.setItem(
        Nasehat(
          id: id,
          topicId: 't',
          title: title,
          published: true,
          order: order,
        ),
      );
    }
    final store = await newStore(backend);
    // Pembaca: urutan nomor, bukan abjad; tulisan lama tanpa nomor di belakang.
    expect(store.inTopic('t').map((n) => n.title), [
      'Kewajiban Zakat',
      'Zakat Fithrah',
      'Amil',
      'Tulisan lama',
    ]);

    await store.signIn('mubaligh@contoh.id', 'benar');
    await pumpEventQueue();
    expect(store.nextOrder('t'), 4);
    final list = store.writtenIn('t');
    // "Amil" digeser ke paling atas.
    list.insert(0, list.removeAt(2));
    expect(await store.reorder(list), isNull);
    await pumpEventQueue();
    expect(store.writtenIn('t').map((n) => n.title), [
      'Amil',
      'Kewajiban Zakat',
      'Zakat Fithrah',
      'Tulisan lama',
    ]);
    expect(store.writtenIn('t').map((n) => n.order), [1, 2, 3, 4]);

    await store.signOut();
    await pumpEventQueue();
    expect(store.inTopic('t').first.title, 'Amil');
  });

  test('ukuran huruf Arab tersimpan di perangkat', () async {
    final store = await seeded();
    expect(store.arabicSize, 0);
    await store.setArabicSize(2);
    expect((await newStore(MemoryBackend())).arabicSize, 2);
  });

  testWidgets('logo tampil dulu, lalu beranda', (tester) async {
    final backend = MemoryBackend();
    await backend.setTopic(Topic(id: 't', name: 'Shodaqoh'));
    await backend.setItem(
      Nasehat(id: 'n', topicId: 't', title: 'Judul uji', published: true),
    );
    final store = Store(backend, await SharedPreferences.getInstance());
    await tester.pumpWidget(NasehatApp(store: store));
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Shodaqoh'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Shodaqoh'), findsWidgets);
    expect(find.text('Topik'), findsOneWidget);
  });

  testWidgets('mubaligh membuat topik dan nasehat, lalu pembaca melihatnya', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 4200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final store = Store(MemoryBackend(), await SharedPreferences.getInstance());
    await tester.pumpWidget(NasehatApp(store: store, splash: Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada nasehat yang diterbitkan.'), findsOneWidget);

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Lainnya'));
    await tap(find.text('Masuk sebagai mubaligh'));
    await tester.enterText(
      find.byKey(const Key('email')),
      'mubaligh@contoh.id',
    );
    await tester.enterText(find.byKey(const Key('password')), 'salah');
    await tap(find.text('Masuk'));
    expect(find.text('Email atau kata sandi salah.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('password')), 'benar');
    await tap(find.text('Masuk'));
    await tap(find.text('Kelola topik'));
    await tester.enterText(find.byKey(const Key('topicName')), 'Zakat');
    await tap(find.text('Tambah topik'));
    await tap(find.byTooltip('Kembali'));

    await tap(find.text('Tulis nasehat baru'));

    // Topik yang sedang dipilih lalu dihapus: form tidak rusak dan minta pilih ulang.
    await tap(find.text('Tambah atau ubah topik'));
    await tester.enterText(find.byKey(const Key('topicName')), 'Sementara');
    await tap(find.text('Tambah topik'));
    await tap(find.byTooltip('Kembali'));
    await tap(find.byType(DropdownButtonFormField<String>));
    await tap(find.text('Sementara').last);
    await tap(find.text('Tambah atau ubah topik'));
    // Urutan A-Z: "Sementara" di atas "Zakat".
    await tap(find.byTooltip('Hapus topik').first);
    await tap(find.byTooltip('Kembali'));
    expect(tester.takeException(), isNull);
    expect(find.text('Sementara'), findsNothing);
    await tester.enterText(find.byKey(const Key('title')), 'Tanpa topik');
    await tap(find.text('Terbitkan'));
    expect(find.text('Pilih topik dan isi judul dulu.'), findsOneWidget);

    await tap(find.byType(DropdownButtonFormField<String>));
    await tap(find.text('Zakat').last);
    await tester.enterText(find.byKey(const Key('title')), 'Zakat fitrah');
    await tester.enterText(
      find.byKey(const Key('translation_0')),
      'Dalil pertama',
    );
    await tester.enterText(
      find.byKey(const Key('story_0')),
      'Cerita dalil pertama',
    );
    await tap(find.text('Tambah dalil'));
    expect(find.text('Dalil 2'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('translation_1')),
      'Dalil kedua',
    );
    await tap(find.byTooltip('Pindahkan dalil 2 ke atas'));
    await tap(find.text('Terbitkan'));
    expect(store.written.single.dalil.map((d) => d.translation), [
      'Dalil kedua',
      'Dalil pertama',
    ]);
    // Halaman mubaligh hanya menampilkan topik; judul ada di dalamnya.
    expect(find.text('Zakat fitrah'), findsNothing);
    await tap(find.text('Zakat'));
    expect(find.text('Zakat fitrah'), findsOneWidget);
    await tap(find.byTooltip('Kembali'));
    await tap(find.byTooltip('Kembali'));
    await tap(find.text('Beranda'));

    await tap(find.text('Zakat').last);
    await tap(find.text('Zakat fitrah'));
    expect(find.text('Dalil pertama'), findsOneWidget);
    expect(find.text('Dalil kedua'), findsOneWidget);
    expect(find.text('Cerita dalil pertama'), findsOneWidget);
    await tap(find.byTooltip('Simpan ke favorit'));
    expect(find.byTooltip('Hapus dari favorit'), findsOneWidget);
  });
}
