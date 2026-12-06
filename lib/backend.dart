import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'models.dart';

enum Role { signedOut, notTeacher, teacher }

/// Satu baris daftar perubahan. [data] null berarti harus dibuang dari HP pembaca.
class Change {
  const Change(this.kind, this.id, this.data);

  static const topic = 'topik';
  static const item = 'nasehat';

  factory Change.ofTopic(Topic t) => Change(topic, t.id, t.toJson());

  /// Draf dan yang terhapus tidak membawa isi, agar tidak bocor ke pembaca.
  factory Change.ofItem(Nasehat n) =>
      Change(item, n.id, n.published && !n.deleted ? n.toJson() : null);

  final String kind;
  final String id;
  final Map<String, dynamic>? data;

  String get key => '${kind}_$id';
}

class ChangeBatch {
  const ChangeBatch(this.changes, {this.cursor, this.confirmed = false});

  final List<Change> changes;

  /// Waktu server perubahan terakhir; null jika belum pasti dari server.
  final DateTime? cursor;
  final bool confirmed;
}

class Account {
  const Account(this.role, {this.uid = '', this.email = ''});

  final Role role;
  final String uid;
  final String email;
}

/// Pemisah antara aplikasi dan Firebase, agar bisa diganti saat tes.
abstract class Backend {
  /// Perubahan setelah [since]; null berarti semuanya. Dipakai pembaca.
  Stream<ChangeBatch> changes(DateTime? since);

  /// Seluruh isi koleksi, termasuk draf. Hanya dipakai mubaligh.
  Stream<List<Topic>> allTopics();
  Stream<List<Nasehat>> allItems();

  /// Mengisi daftar perubahan dari tulisan lama, cukup sekali.
  Future<void> ensureFeed();

  Stream<Account> account();

  /// Mengembalikan pesan kesalahan, atau null jika berhasil.
  Future<String?> signIn(String email, String password);
  Future<void> signOut();

  Future<void> setTopic(Topic topic);
  Future<void> deleteTopic(String id);
  Future<void> setItem(Nasehat nasehat);

  /// Banyak nasehat sekaligus (impor, ubah urutan): berhasil atau gagal bersama.
  Future<void> setItems(List<Nasehat> items);
}

class FirebaseBackend implements Backend {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get _feed =>
      _db.collection('umpan');

  @override
  Stream<ChangeBatch> changes(DateTime? since) {
    var query = _feed.orderBy('updatedAt');
    if (since != null) {
      // Mundur semenit agar perubahan yang berdekatan tidak terlewat.
      final from = since.subtract(const Duration(minutes: 1));
      query = query.where('updatedAt', isGreaterThan: Timestamp.fromDate(from));
    }
    return query.snapshots(includeMetadataChanges: true).map((snapshot) {
      final changes = <Change>[];
      DateTime? cursor;
      for (final doc in snapshot.docs) {
        if (doc.metadata.hasPendingWrites) continue;
        final value = doc.data();
        changes.add(
          Change(
            value['kind'] as String,
            value['id'] as String,
            value['data'] as Map<String, dynamic>?,
          ),
        );
        cursor = (value['updatedAt'] as Timestamp).toDate();
      }
      // Hasil dari cache bisa tidak lengkap, jadi penanda tidak dimajukan.
      final confirmed = !snapshot.metadata.isFromCache;
      return ChangeBatch(
        changes,
        cursor: confirmed ? cursor : null,
        confirmed: confirmed,
      );
    });
  }

  @override
  Stream<List<Topic>> allTopics() => _db
      .collection('topik')
      .snapshots()
      .map((s) => [for (final d in s.docs) Topic.fromJson(d.data())]);

  @override
  Stream<List<Nasehat>> allItems() => _db
      .collection('nasehat')
      .snapshots()
      .map((s) => [for (final d in s.docs) Nasehat.fromJson(d.data())]);

  @override
  Future<void> ensureFeed() async {
    const server = GetOptions(source: Source.server);
    // Penanda ini tanpa updatedAt, jadi tidak ikut terbaca oleh pembaca.
    final marker = _feed.doc('_meta');
    if ((await marker.get(server)).exists) return;
    final topics = await _db.collection('topik').get(server);
    final items = await _db.collection('nasehat').get(server);
    final changes = [
      for (final d in topics.docs) Change.ofTopic(Topic.fromJson(d.data())),
      for (final d in items.docs) Change.ofItem(Nasehat.fromJson(d.data())),
    ];
    for (final change in changes) {
      await _feed.doc(change.key).set(_entry(change));
    }
    await marker.set({'ready': true});
  }

  Map<String, dynamic> _entry(Change change) => {
    'kind': change.kind,
    'id': change.id,
    'data': change.data,
    'updatedAt': FieldValue.serverTimestamp(),
  };

  @override
  Stream<Account> account() => _auth.authStateChanges().asyncMap((user) async {
    if (user == null) return const Account(Role.signedOut);
    var teacher = false;
    try {
      teacher = (await _db.collection('mubaligh').doc(user.uid).get()).exists;
    } on FirebaseException {
      // Tidak bisa memastikan, perlakukan sebagai bukan mubaligh.
    }
    return Account(
      teacher ? Role.teacher : Role.notTeacher,
      uid: user.uid,
      email: user.email ?? '',
    );
  });

  @override
  Future<String?> signIn(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
      return null;
    } on FirebaseAuthException catch (e) {
      return switch (e.code) {
        'network-request-failed' => 'Tidak ada koneksi internet.',
        'too-many-requests' => 'Terlalu banyak percobaan. Coba lagi nanti.',
        'operation-not-allowed' => 'Login email belum diaktifkan di Firebase.',
        _ => 'Email atau kata sandi salah.',
      };
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  /// Data asli dan daftar perubahan ditulis sekaligus, berhasil atau gagal bersama.
  Future<void> _write(
    DocumentReference<Map<String, dynamic>> doc,
    Map<String, dynamic>? value,
    Change change,
  ) {
    final batch = _db.batch();
    value == null ? batch.delete(doc) : batch.set(doc, value);
    batch.set(_feed.doc(change.key), _entry(change));
    return batch.commit();
  }

  @override
  Future<void> setTopic(Topic topic) => _write(
    _db.collection('topik').doc(topic.id),
    topic.toJson(),
    Change.ofTopic(topic),
  );

  @override
  Future<void> deleteTopic(String id) => _write(
    _db.collection('topik').doc(id),
    null,
    Change(Change.topic, id, null),
  );

  @override
  Future<void> setItems(List<Nasehat> items) async {
    // Satu batch Firestore paling banyak 500 tulisan; tiap nasehat butuh dua.
    for (var start = 0; start < items.length; start += 200) {
      final batch = _db.batch();
      for (final n in items.skip(start).take(200)) {
        final change = Change.ofItem(n);
        batch.set(_db.collection('nasehat').doc(n.id), n.toJson());
        batch.set(_feed.doc(change.key), _entry(change));
      }
      await batch.commit();
    }
  }

  @override
  Future<void> setItem(Nasehat nasehat) => _write(
    _db.collection('nasehat').doc(nasehat.id),
    nasehat.toJson(),
    Change.ofItem(nasehat),
  );
}
