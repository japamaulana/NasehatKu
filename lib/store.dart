import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend.dart';
import 'models.dart';
import 'reader_cache.dart';

/// Buang harakat dan seragamkan alif agar pencarian Arab tidak perlu persis.
/// Angka Arab (U+0660 sampai U+0669) sengaja tidak ikut dibuang.
String normalize(String text) => text
    .toLowerCase()
    .replaceAll(
      RegExp('[\u0610-\u061A\u0640\u064B-\u065F\u0670\u06D6-\u06ED]'),
      '',
    )
    .replaceAll(RegExp('[آأإٱ]'), 'ا')
    .trim();

/// Pembaca memakai salinan di perangkat; mubaligh memakai data lengkap dari [Backend].
/// Favorit disimpan di perangkat.
class Store extends ChangeNotifier {
  Store(this._backend, this._prefs) : _cache = ReaderCache(_prefs) {
    _favorites.addAll(_prefs.getStringList(_favoritesKey) ?? const []);
    loading = _cache.isEmpty;
    // Saat offline tanpa salinan, jangan memutar terus.
    if (loading) _patience = Timer(const Duration(seconds: 6), _stopLoading);
    _changeSub = _backend.changes(_cache.cursor).listen((batch) {
      _cache.apply(batch);
      if (batch.confirmed) failed = false;
      if (batch.confirmed || batch.changes.isNotEmpty) {
        _patience?.cancel();
        loading = false;
      }
      notifyListeners();
    }, onError: _fail);
    _accountSub = _backend.account().listen((next) {
      final wasTeacher = isTeacher;
      account = next;
      if (wasTeacher != isTeacher) _watchAll(isTeacher);
      notifyListeners();
    }, onError: _fail);
  }

  static const _favoritesKey = 'nasehatku.favorit';
  static const _lastReadKey = 'nasehatku.terakhir';
  static const _arabicKey = 'nasehatku.ukuranArab';

  /// Pilihan ukuran huruf Arab: kecil, sedang, besar.
  static const arabicSizes = [30.0, 36.0, 44.0];

  final Backend _backend;
  final SharedPreferences _prefs;
  final ReaderCache _cache;
  final List<Topic> _allTopics = [];
  final List<Nasehat> _allItems = [];
  final Set<String> _favorites = {};
  late final StreamSubscription<ChangeBatch> _changeSub;
  late final StreamSubscription<Account> _accountSub;
  StreamSubscription<List<Topic>>? _topicSub;
  StreamSubscription<List<Nasehat>>? _itemSub;
  Timer? _patience;

  /// Dipanggil jika tulisan yang sudah dianggap terkirim ternyata ditolak server.
  void Function(String message)? onLateError;

  Account account = const Account(Role.signedOut);
  bool loading = true;
  bool failed = false;

  bool get isTeacher => account.role == Role.teacher;

  Iterable<Topic> get _topics => isTeacher ? _allTopics : _cache.topics.values;
  Iterable<Nasehat> get _items => isTeacher ? _allItems : _cache.items.values;

  /// Data lengkap hanya diambil selama mubaligh masuk.
  void _watchAll(bool enabled) {
    _topicSub?.cancel();
    _itemSub?.cancel();
    _allTopics.clear();
    _allItems.clear();
    if (!enabled) return;
    _topicSub = _backend.allTopics().listen((list) {
      _allTopics
        ..clear()
        ..addAll(list);
      notifyListeners();
    }, onError: _fail);
    _itemSub = _backend.allItems().listen((list) {
      _allItems
        ..clear()
        ..addAll(list);
      notifyListeners();
    }, onError: _fail);
    _backend.ensureFeed().catchError((Object error) {
      debugPrint('Daftar perubahan belum lengkap: $error');
    });
  }

  void _stopLoading() {
    loading = false;
    notifyListeners();
  }

  void _fail(Object error) {
    debugPrint('Gagal memuat data: $error');
    _patience?.cancel();
    loading = false;
    failed = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _patience?.cancel();
    _changeSub.cancel();
    _accountSub.cancel();
    _topicSub?.cancel();
    _itemSub?.cancel();
    super.dispose();
  }

  Future<String?> signIn(String email, String password) =>
      _backend.signIn(email, password);

  Future<void> signOut() => _backend.signOut();

  static int _lastId = 0;

  /// Unik walau dipanggil berkali-kali dalam satu milidetik (di web, jam hanya
  /// sampai milidetik), misalnya saat menyimpan banyak nasehat dari file Word.
  static String newId() {
    var now = DateTime.now().microsecondsSinceEpoch;
    if (now <= _lastId) now = _lastId + 1;
    _lastId = now;
    return '$now';
  }

  List<Topic> get topics =>
      [..._topics]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  Topic? topic(String id) => _topics.where((t) => t.id == id).firstOrNull;

  Nasehat? item(String id) => _items.where((n) => n.id == id).firstOrNull;

  /// Untuk mubaligh: draf dan terbit, terbaru di atas.
  List<Nasehat> get written =>
      _items.where((n) => !n.deleted).toList().reversed.toList();

  /// Untuk mubaligh: draf dan terbit di satu topik, sesuai urutan yang diatur.
  List<Nasehat> writtenIn(String topicId) =>
      written.where((n) => n.topicId == topicId).toList()..sort(byOrder);

  /// Urutan yang diatur mubaligh; tulisan lama tanpa urutan di belakang, A-Z.
  static int byOrder(Nasehat a, Nasehat b) {
    int key(Nasehat n) => n.order > 0 ? n.order : 1 << 30;
    final byKey = key(a).compareTo(key(b));
    return byKey != 0
        ? byKey
        : a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }

  /// Nomor urut untuk tulisan baru: paling bawah di topiknya.
  int nextOrder(String topicId) =>
      writtenIn(topicId).fold(0, (top, n) => n.order > top ? n.order : top) + 1;

  /// Menyimpan urutan baru; hanya yang nomornya berubah yang ditulis.
  Future<String?> reorder(List<Nasehat> ordered) async {
    final changed = [
      for (final (i, n) in ordered.indexed)
        if (n.order != i + 1) n.copyWith(order: i + 1),
    ];
    // Langsung tampil tanpa menunggu server, agar daftar tidak melompat balik.
    for (final n in changed) {
      final at = _allItems.indexWhere((x) => x.id == n.id);
      if (at >= 0) _allItems[at] = n;
    }
    notifyListeners();
    return changed.isEmpty ? null : saveAll(changed);
  }

  List<Nasehat> get trash => _items.where((n) => n.deleted).toList();

  /// Untuk pembaca: hanya yang sudah terbit.
  List<Nasehat> get published =>
      _items.where((n) => n.published && !n.deleted).toList()..sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );

  List<Nasehat> inTopic(String topicId) =>
      published.where((n) => n.topicId == topicId).toList()..sort(byOrder);

  List<Nasehat> get favorites =>
      published.where((n) => _favorites.contains(n.id)).toList();

  /// Nasehat terbit yang terakhir dibuka di perangkat ini.
  Nasehat? get lastRead {
    final id = _prefs.getString(_lastReadKey);
    return published.where((n) => n.id == id).firstOrNull;
  }

  Future<void> markRead(String id) async {
    final write = _prefs.setString(_lastReadKey, id);
    notifyListeners();
    await write;
  }

  int get arabicSize =>
      (_prefs.getInt(_arabicKey) ?? 0).clamp(0, arabicSizes.length - 1);

  Future<void> setArabicSize(int index) async {
    final write = _prefs.setInt(_arabicKey, index);
    notifyListeners();
    await write;
  }

  bool isFavorite(String id) => _favorites.contains(id);

  /// Topik yang punya nasehat terbit dan cocok dengan kata pencarian.
  List<Topic> search(String query) {
    final q = normalize(query);
    return topics.where((t) {
      final entries = inTopic(t.id);
      if (entries.isEmpty) return false;
      final text = [
        t.name,
        t.keywords,
        t.arabic,
        for (final n in entries) n.searchText,
      ].join(' ');
      return normalize(text).contains(q);
    }).toList();
  }

  bool topicNameTaken(String name, {String? exceptId}) => _topics.any(
    (t) =>
        t.id != exceptId && t.name.toLowerCase() == name.trim().toLowerCase(),
  );

  bool topicInUse(String id) => _items.any((n) => n.topicId == id);

  Future<String?> saveTopic(Topic topic) => _write(_backend.setTopic(topic));

  Future<String?> removeTopic(String id) async =>
      topicInUse(id) ? null : _write(_backend.deleteTopic(id));

  Future<String?> save(Nasehat nasehat) => _write(_backend.setItem(nasehat));

  Future<String?> saveAll(List<Nasehat> items) =>
      _write(_backend.setItems(items));

  Future<String?> setDeleted(Nasehat nasehat, bool deleted) =>
      save(nasehat.copyWith(deleted: deleted));

  Future<void> toggleFavorite(String id) async {
    if (!_favorites.remove(id)) _favorites.add(id);
    notifyListeners();
    await _prefs.setStringList(_favoritesKey, _favorites.toList());
  }

  /// Saat offline, Firestore mengantre tulisan dan baru selesai setelah tersambung,
  /// jadi batas waktu tidak dianggap gagal.
  Future<String?> _write(Future<void> operation) async {
    try {
      await operation.timeout(const Duration(seconds: 4));
    } on TimeoutException {
      // Tetap dipantau: penolakan yang datang belakangan harus diberitahukan.
      operation.catchError((Object error) {
        debugPrint('Gagal menyimpan (belakangan): $error');
        onLateError?.call(
          'Tulisan terakhir gagal tersimpan di server. Buka lagi dan simpan ulang.',
        );
      });
      return null;
    } catch (error) {
      debugPrint('Gagal menyimpan: $error');
      return 'Gagal menyimpan. Periksa koneksi dan akun mubaligh.';
    }
    return null;
  }
}
