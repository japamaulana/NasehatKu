import 'package:material_ui/material_ui.dart';

import 'backend.dart';
import 'import_page.dart';
import 'models.dart';
import 'reader.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Menampilkan form login, atau halaman mubaligh jika sudah masuk.
class TeacherGate extends StatefulWidget {
  const TeacherGate({super.key, required this.store});

  final Store store;

  @override
  State<TeacherGate> createState() => _TeacherGateState();
}

class _TeacherGateState extends State<TeacherGate> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.store.signIn(_email.text.trim(), _password.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => switch (widget.store.account.role) {
      Role.teacher => TeacherPage(store: widget.store),
      Role.signedOut => _page(_loginForm()),
      Role.notTeacher => _page(_notTeacher()),
    },
  );

  Widget _page(List<Widget> children) => Scaffold(
    appBar: AppBar(title: const Text('Mubaligh')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      children: children,
    ),
  );

  Widget _intro(IconData icon, String title, String text) => Column(
    children: [
      CircleAvatar(
        radius: 32,
        backgroundColor: sand,
        child: Icon(icon, size: 30, color: brown),
      ),
      const SizedBox(height: 16),
      Text(
        title,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: brownDark,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: muted, height: 1.6),
      ),
      const SizedBox(height: 28),
    ],
  );

  List<Widget> _loginForm() => [
    _intro(
      Icons.edit_note,
      'Khusus mubaligh',
      'Masuk untuk menulis dan menerbitkan nasehat.\n'
          'Pembaca tidak perlu masuk.',
    ),
    TextField(
      key: const Key('email'),
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      autocorrect: false,
      decoration: const InputDecoration(
        labelText: 'Email',
        prefixIcon: Icon(Icons.mail_outline),
      ),
    ),
    const SizedBox(height: 12),
    TextField(
      key: const Key('password'),
      controller: _password,
      obscureText: _hidden,
      onSubmitted: (_) => _signIn(),
      decoration: InputDecoration(
        labelText: 'Kata sandi',
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          tooltip: _hidden ? 'Tampilkan kata sandi' : 'Sembunyikan kata sandi',
          icon: Icon(
            _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
    ),
    if (_error != null)
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(_error!, style: const TextStyle(color: danger)),
      ),
    const SizedBox(height: 24),
    FilledButton(
      onPressed: _busy ? null : _signIn,
      child: Text(_busy ? 'Memeriksa...' : 'Masuk'),
    ),
  ];

  List<Widget> _notTeacher() => [
    _intro(
      Icons.lock_outline,
      'Belum terdaftar',
      'Akun ${widget.store.account.email} belum terdaftar sebagai mubaligh. '
          'Kirim kode di bawah ini kepada pengelola aplikasi.',
    ),
    Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: sand,
        borderRadius: BorderRadius.circular(10),
      ),
      child: SelectableText(
        widget.store.account.uid,
        textAlign: TextAlign.center,
        style: const TextStyle(color: brownDark, fontWeight: FontWeight.w500),
      ),
    ),
    const SizedBox(height: 24),
    OutlinedButton(
      onPressed: widget.store.signOut,
      child: const Text('Keluar'),
    ),
  ];
}

/// Menampilkan pesan jika penyimpanan ditolak.
Future<void> report(BuildContext context, Future<String?> write) async {
  final messenger = ScaffoldMessenger.of(context);
  final error = await write;
  if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
}

/// Memindahkan ke Terhapus, dengan pilihan untuk mengurungkan.
Future<void> moveToTrash(BuildContext context, Store store, Nasehat n) async {
  final messenger = ScaffoldMessenger.of(context);
  final error = await store.setDeleted(n, true);
  messenger.showSnackBar(
    SnackBar(
      content: Text(error ?? '"${n.title}" dipindahkan ke Terhapus.'),
      action: error != null
          ? null
          : SnackBarAction(
              label: 'Urungkan',
              onPressed: () => store.setDeleted(n, false),
            ),
    ),
  );
}

class TeacherPage extends StatelessWidget {
  const TeacherPage({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Halaman mubaligh'),
      actions: [
        IconButton(
          tooltip: 'Keluar',
          icon: const Icon(Icons.logout),
          onPressed: store.signOut,
        ),
      ],
    ),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final written = store.written;
        final published = written.where((n) => n.published).length;
        return ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  _stat('$published', 'Terbit'),
                  const SizedBox(width: 10),
                  _stat('${written.length - published}', 'Draf'),
                  const SizedBox(width: 10),
                  _stat('${store.topics.length}', 'Topik'),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      onPressed: () => open(context, FormPage(store: store)),
                      icon: const Icon(Icons.add),
                      label: const Text('Tulis nasehat baru'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      onPressed: () => open(context, TopicsPage(store: store)),
                      child: const Text('Kelola topik'),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: OutlinedButton.icon(
                onPressed: () => open(context, ImportPage(store: store)),
                icon: const Icon(Icons.upload_file),
                label: const Text('Isi dari file Word'),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 4),
              child: SectionLabel('Tulisan per topik'),
            ),
            if (store.topics.isEmpty)
              const EmptyNote(
                'Belum ada topik.\nTambahkan lewat Kelola topik.',
                icon: Icons.folder_open_outlined,
              ),
            for (final (i, topic) in store.topics.indexed)
              ListRow(
                number: i + 1,
                title: topic.name,
                subtitle: _count(store.writtenIn(topic.id)),
                arabic: topic.arabic,
                onTap: () => open(
                  context,
                  TopicWritingsPage(store: store, topicId: topic.id),
                ),
              ),
            if (store.trash.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 24, 20, 4),
                child: SectionLabel('Terhapus'),
              ),
              for (final (i, n) in store.trash.indexed)
                ListRow(
                  number: i + 1,
                  title: n.title,
                  subtitle: store.topic(n.topicId)?.name ?? '',
                  trailing: TextButton(
                    onPressed: () =>
                        report(context, store.setDeleted(n, false)),
                    child: const Text('Pulihkan'),
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );

  Widget _stat(String value, String label) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              color: brownDark,
              fontSize: 22,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(label, style: const TextStyle(color: muted, fontSize: 12)),
        ],
      ),
    ),
  );
}

/// Jumlah tulisan per topik, dipisah antara terbit dan draf.
String _count(List<Nasehat> list) {
  final published = list.where((n) => n.published).length;
  return '$published terbit · ${list.length - published} draf';
}

class TopicWritingsPage extends StatelessWidget {
  const TopicWritingsPage({
    super.key,
    required this.store,
    required this.topicId,
  });

  final Store store;
  final String topicId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final entries = store.writtenIn(topicId);
      return Scaffold(
        appBar: AppBar(title: Text(store.topic(topicId)?.name ?? 'Topik')),
        body: ReorderableListView.builder(
          padding: const EdgeInsets.only(bottom: 32),
          buildDefaultDragHandles: false,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: FilledButton.icon(
                  onPressed: () =>
                      open(context, FormPage(store: store, topicId: topicId)),
                  icon: const Icon(Icons.add),
                  label: const Text('Tulis di topik ini'),
                ),
              ),
              if (entries.length > 1)
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Text(
                    'Urutan ini sama dengan yang dilihat pembaca. Tahan dan '
                    'geser tanda ≡ untuk mengubahnya.',
                    style: TextStyle(color: muted, fontSize: 13, height: 1.5),
                  ),
                ),
              if (entries.isEmpty)
                const EmptyNote(
                  'Belum ada tulisan di topik ini.',
                  icon: Icons.edit_note,
                ),
            ],
          ),
          itemCount: entries.length,
          onReorderItem: (from, to) {
            final list = [...entries];
            list.insert(to, list.removeAt(from));
            report(context, store.reorder(list));
          },
          itemBuilder: (context, i) {
            final n = entries[i];
            return Material(
              key: ValueKey(n.id),
              color: ground,
              child: ListRow(
                number: i + 1,
                title: n.title,
                subtitle: n.summary,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusChip(published: n.published),
                    IconButton(
                      tooltip: 'Hapus',
                      color: muted,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => moveToTrash(context, store, n),
                    ),
                    if (entries.length > 1)
                      ReorderableDragStartListener(
                        index: i,
                        child: const Tooltip(
                          message: 'Geser untuk mengubah urutan',
                          child: SizedBox.square(
                            dimension: 48,
                            child: Icon(Icons.drag_handle, color: muted),
                          ),
                        ),
                      ),
                  ],
                ),
                onTap: () => open(context, FormPage(store: store, existing: n)),
              ),
            );
          },
        ),
      );
    },
  );
}

class TopicsPage extends StatefulWidget {
  const TopicsPage({super.key, required this.store});

  final Store store;

  @override
  State<TopicsPage> createState() => _TopicsPageState();
}

class _TopicsPageState extends State<TopicsPage> {
  final _name = TextEditingController();
  final _keywords = TextEditingController();
  final _arabic = TextEditingController();
  String? _editing;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _keywords.dispose();
    _arabic.dispose();
    super.dispose();
  }

  void _edit(Topic? t) => setState(() {
    _editing = t?.id;
    _name.text = t?.name ?? '';
    _keywords.text = t?.keywords ?? '';
    _arabic.text = t?.arabic ?? '';
    _error = null;
  });

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty || widget.store.topicNameTaken(name, exceptId: _editing)) {
      setState(() => _error = 'Nama topik kosong atau sudah ada.');
      return;
    }
    report(
      context,
      widget.store.saveTopic(
        Topic(
          id: _editing ?? Store.newId(),
          name: name,
          keywords: _keywords.text.trim(),
          arabic: _arabic.text.trim(),
        ),
      ),
    );
    _edit(null);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kelola topik')),
    body: ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Group(
            label: _editing == null ? 'Topik baru' : 'Ubah topik',
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const Key('topicName'),
                      controller: _name,
                      decoration: InputDecoration(
                        labelText: 'Nama topik',
                        errorText: _error,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('topicArabic'),
                      controller: _arabic,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(fontFamily: 'Amiri', fontSize: 22),
                      decoration: const InputDecoration(
                        labelText: 'Nama Arab (boleh kosong)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _keywords,
                      decoration: const InputDecoration(
                        labelText: 'Ejaan lain (boleh kosong)',
                        helperText:
                            'Pisahkan dengan koma, misalnya: sedekah, sodaqoh',
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _save,
                      child: Text(
                        _editing == null ? 'Tambah topik' : 'Simpan perubahan',
                      ),
                    ),
                    if (_editing != null)
                      TextButton(
                        onPressed: () => _edit(null),
                        child: const Text('Batal ubah'),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 24, 20, 4),
            child: SectionLabel('Semua topik · ketuk untuk mengubah'),
          ),
          for (final (i, t) in widget.store.topics.indexed)
            ListRow(
              number: i + 1,
              title: t.name,
              subtitle: t.keywords,
              arabic: t.arabic,
              onTap: () => _edit(t),
              // Topik yang sudah dipakai tulisan tidak bisa dihapus.
              trailing: widget.store.topicInUse(t.id)
                  ? null
                  : IconButton(
                      tooltip: 'Hapus topik',
                      color: muted,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () {
                        report(context, widget.store.removeTopic(t.id));
                        _edit(null);
                      },
                    ),
            ),
        ],
      ),
    ),
  );
}

class FormPage extends StatefulWidget {
  const FormPage({super.key, required this.store, this.existing, this.topicId});

  final Store store;
  final Nasehat? existing;

  /// Topik yang sudah dipilih saat menulis dari halaman topik.
  final String? topicId;

  @override
  State<FormPage> createState() => _FormPageState();
}

/// Isian satu dalil di form.
class _DalilFields {
  _DalilFields(Dalil d)
    : arabic = TextEditingController(text: d.arabic),
      translation = TextEditingController(text: d.translation),
      source = TextEditingController(text: d.source),
      story = TextEditingController(text: d.story);

  final TextEditingController arabic;
  final TextEditingController translation;
  final TextEditingController source;
  final TextEditingController story;

  Dalil get value => Dalil(
    arabic: arabic.text.trim(),
    translation: translation.text.trim(),
    source: source.text.trim(),
    story: story.text.trim(),
  );

  void dispose() {
    arabic.dispose();
    translation.dispose();
    source.dispose();
    story.dispose();
  }
}

class _FormPageState extends State<FormPage> {
  static const _labels = {
    'title': 'Judul',
    'explanation': 'Penjelasan',
    'context': 'Konteks',
    'practice': 'Yang bisa diamalkan',
  };

  static const _hints = {
    'context': 'Latar belakang atau kapan nasehat ini berlaku',
  };

  late final Map<String, TextEditingController> _fields;
  final List<_DalilFields> _dalil = [];
  late final String _id;
  String? _topicId;

  /// Naik setiap kali pilihan topik dikosongkan, agar dropdown dibuat ulang.
  int _topicResets = 0;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final json = widget.existing?.toJson() ?? const <String, dynamic>{};
    _fields = {
      for (final key in _labels.keys)
        key: TextEditingController(text: json[key] as String? ?? ''),
    };
    _dalil.addAll([
      for (final d in widget.existing?.dalil ?? const <Dalil>[])
        _DalilFields(d),
    ]);
    if (_dalil.isEmpty) _dalil.add(_DalilFields(const Dalil()));
    _id = widget.existing?.id ?? Store.newId();
    _topicId = widget.existing?.topicId ?? widget.topicId;
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    for (final d in _dalil) {
      d.dispose();
    }
    super.dispose();
  }

  void _addDalil() => setState(() => _dalil.add(_DalilFields(const Dalil())));

  void _moveDalil(int from, int to) =>
      setState(() => _dalil.insert(to, _dalil.removeAt(from)));

  Future<void> _removeDalil(_DalilFields d) async {
    final number = _dalil.indexOf(d) + 1;
    if (!d.value.isEmpty) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Hapus dalil $number?'),
          content: const Text('Isi dalil ini akan hilang dari form.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: danger),
              child: const Text('Hapus'),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    setState(() => _dalil.remove(d));
    // Dibuang setelah kolomnya hilang dari layar.
    WidgetsBinding.instance.addPostFrameCallback((_) => d.dispose());
  }

  /// Null jika topik atau judul belum diisi.
  Nasehat? _build({required bool published}) {
    final values = {
      for (final e in _fields.entries) e.key: e.value.text.trim(),
    };
    if (_topicId == null ||
        widget.store.topic(_topicId!) == null ||
        values['title']!.isEmpty) {
      setState(() => _error = 'Pilih topik dan isi judul dulu.');
      return null;
    }
    setState(() => _error = null);
    final existing = widget.existing;
    return Nasehat.fromJson({
      ...values,
      'id': _id,
      'topicId': _topicId,
      'published': published,
      // Pindah topik atau tulisan baru: masuk paling bawah topiknya.
      'order': existing != null && existing.topicId == _topicId
          ? existing.order
          : widget.store.nextOrder(_topicId!),
      'dalil': [
        for (final d in _dalil)
          if (!d.value.isEmpty) d.value.toJson(),
      ],
    });
  }

  void _preview() {
    final nasehat = _build(published: false);
    if (nasehat == null) return;
    open(
      context,
      DetailPage(store: widget.store, nasehat: nasehat, preview: true),
    );
  }

  Future<void> _save({required bool published}) async {
    final nasehat = _build(published: published);
    if (nasehat == null) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    final error = await widget.store.save(nasehat);
    if (!mounted) return;
    setState(() => _saving = false);
    // Jika gagal, tetap di form agar ketikan tidak hilang.
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
    } else {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.existing == null ? 'Tulis nasehat' : 'Ubah nasehat'),
      actions: [
        IconButton(
          tooltip: 'Pratinjau',
          icon: const Icon(Icons.visibility_outlined),
          onPressed: _preview,
        ),
      ],
    ),
    // SingleChildScrollView menjaga semua kolom tetap hidup saat digulir.
    body: SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _group('Topik dan judul', [
            ListenableBuilder(
              listenable: widget.store,
              builder: (context, _) {
                // Topik terpilih bisa dihapus dari halaman topik saat form masih terbuka.
                if (_topicId != null && widget.store.topic(_topicId!) == null) {
                  _topicId = null;
                  _topicResets++;
                }
                return DropdownButtonFormField<String>(
                  key: ValueKey(_topicResets),
                  initialValue: _topicId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Topik'),
                  items: [
                    for (final t in widget.store.topics)
                      DropdownMenuItem(value: t.id, child: Text(t.name)),
                  ],
                  onChanged: (v) => _topicId = v,
                );
              },
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => open(context, TopicsPage(store: widget.store)),
                child: const Text('Tambah atau ubah topik'),
              ),
            ),
            _field('title'),
          ]),
          _dalilGroup(),
          _group('Isi nasehat', [
            for (final key in ['explanation', 'context', 'practice'])
              _field(key),
          ]),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Text(_error!, style: const TextStyle(color: danger)),
            ),
        ],
      ),
    ),
    bottomNavigationBar: Container(
      decoration: const BoxDecoration(
        color: ground,
        border: Border(top: BorderSide(color: line)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : () => _save(published: false),
                  child: const Text('Simpan draf'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _saving ? null : () => _save(published: true),
                  child: const Text('Terbitkan'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _group(String label, List<Widget> fields) => Group(
    label: label,
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, f) in fields.indexed) ...[
              if (i > 0) const SizedBox(height: 12),
              f,
            ],
          ],
        ),
      ),
    ],
  );

  Widget _dalilGroup() => Group(
    label: 'Dalil',
    children: [
      for (final (i, d) in _dalil.indexed)
        KeyedSubtree(
          key: ObjectKey(d),
          child: Column(
            children: [
              if (i > 0) const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Dalil ${i + 1}',
                            style: const TextStyle(
                              color: brownDark,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (i > 0)
                          IconButton(
                            tooltip: 'Pindahkan dalil ${i + 1} ke atas',
                            color: muted,
                            icon: const Icon(Icons.arrow_upward),
                            onPressed: () => _moveDalil(i, i - 1),
                          ),
                        if (i < _dalil.length - 1)
                          IconButton(
                            tooltip: 'Pindahkan dalil ${i + 1} ke bawah',
                            color: muted,
                            icon: const Icon(Icons.arrow_downward),
                            onPressed: () => _moveDalil(i, i + 1),
                          ),
                        if (_dalil.length > 1)
                          IconButton(
                            tooltip: 'Hapus dalil ${i + 1}',
                            color: muted,
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _removeDalil(d),
                          )
                        else
                          const SizedBox(height: 48),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _input(
                            d.arabic,
                            'Teks Arab',
                            key: Key('arabic_$i'),
                            arabic: true,
                            long: true,
                          ),
                          const SizedBox(height: 12),
                          _input(
                            d.translation,
                            'Artinya',
                            key: Key('translation_$i'),
                            long: true,
                          ),
                          const SizedBox(height: 12),
                          _input(
                            d.source,
                            'Riwayat',
                            key: Key('source_$i'),
                            hint: 'Misalnya: HR Bukhari no. 8 atau QS. At-Taubah: 103',
                          ),
                          const SizedBox(height: 12),
                          _input(
                            d.story,
                            'Cerita tentang dalil ini (boleh kosong)',
                            key: Key('story_$i'),
                            hint: 'Kisah atau peristiwa yang berkaitan',
                            long: true,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: OutlinedButton.icon(
          onPressed: _addDalil,
          icon: const Icon(Icons.add),
          label: const Text('Tambah dalil'),
        ),
      ),
    ],
  );

  Widget _field(String key) => _input(
    _fields[key]!,
    _labels[key]!,
    key: Key(key),
    hint: _hints[key],
    long: key != 'title',
  );

  Widget _input(
    TextEditingController controller,
    String label, {
    Key? key,
    String? hint,
    bool arabic = false,
    bool long = false,
  }) => TextField(
    key: key,
    controller: controller,
    textDirection: arabic ? TextDirection.rtl : null,
    style: arabic ? const TextStyle(fontFamily: 'Amiri', fontSize: 26) : null,
    minLines: long ? 3 : 1,
    maxLines: long ? null : 1,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      alignLabelWithHint: true,
    ),
  );
}
