import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'docx_import.dart';
import 'models.dart';
import 'store.dart';
import 'teacher.dart';
import 'theme.dart';
import 'widgets.dart';

typedef PickedFile = ({String name, Uint8List bytes});

/// Membaca file Word di perangkat, lalu menyimpan isinya sebagai draf.
class ImportPage extends StatefulWidget {
  const ImportPage({super.key, required this.store, this.pick});

  final Store store;

  /// Pengganti pemilih file saat tes.
  final Future<PickedFile?> Function()? pick;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  static const _maxBytes = 20 * 1024 * 1024;

  final _topic = TextEditingController();
  DocxImport? _result;
  String _fileName = '';
  final Set<int> _chosen = {};
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _topic.dispose();
    super.dispose();
  }

  static Future<PickedFile?> _pickDocx() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['docx'],
    );
    if (file == null) return null;
    return (name: file.name, bytes: await file.readAsBytes());
  }

  Future<void> _pick() async {
    setState(() => _error = null);
    final PickedFile? file;
    try {
      file = await (widget.pick ?? _pickDocx)();
    } catch (error) {
      debugPrint('Gagal memilih file: $error');
      setState(() => _error = 'File tidak bisa dibuka.');
      return;
    }
    if (file == null || !mounted) return;
    final name = file.name.toLowerCase();
    final String? problem = switch (name) {
      _ when name.endsWith('.pdf') =>
        'PDF belum bisa dibaca otomatis karena teks Arabnya rusak saat diambil. '
            'Gunakan file Word (.docx) aslinya.',
      _ when name.endsWith('.doc') => 'Ini file Word lama (.doc). Buka di Word, lalu simpan ulang sebagai .docx.',
      _ when !name.endsWith('.docx') => 'Pilih file Word (.docx).',
      _ when file.bytes.length > _maxBytes =>
        'File terlalu besar (lebih dari 20 MB).',
      _ => null,
    };
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    try {
      final result = readDocx(file.bytes, fileName: file.name);
      if (result.items.isEmpty) {
        throw const DocxError('Tidak ditemukan dalil atau teks di file ini.');
      }
      setState(() {
        _result = result;
        _fileName = file!.name;
        _chosen
          ..clear()
          ..addAll(List.generate(result.items.length, (i) => i));
        _topic.text = result.topicName;
      });
    } on DocxError catch (e) {
      setState(() => _error = e.message);
    }
  }

  Topic? _existingTopic() {
    final name = _topic.text.trim().toLowerCase();
    return widget.store.topics
        .where((t) => t.name.toLowerCase() == name)
        .firstOrNull;
  }

  Future<void> _save() async {
    final result = _result!;
    final name = _topic.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Isi nama topik dulu.');
      return;
    }
    final store = widget.store;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    var topic = _existingTopic();
    if (topic == null) {
      topic = Topic(id: Store.newId(), name: name, arabic: result.topicArabic);
      final error = await store.saveTopic(topic);
      if (error != null) {
        if (mounted) setState(() => _busy = false);
        messenger.showSnackBar(SnackBar(content: Text(error)));
        return;
      }
    }
    final items = [
      for (final (i, item) in result.items.indexed)
        if (_chosen.contains(i)) item,
    ];
    // Urutan mengikuti file Word, menyambung di bawah tulisan yang sudah ada.
    final first = store.nextOrder(topic.id);
    final error = await store.saveAll([
      for (final (i, item) in items.indexed)
        item.toNasehat(id: Store.newId(), topicId: topic.id, order: first + i),
    ]);
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${items.length} draf tersimpan di topik ${topic.name}. Periksa lalu terbitkan.',
        ),
      ),
    );
    final topicId = topic.id;
    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => TopicWritingsPage(store: store, topicId: topicId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Isi dari file Word')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (result == null) ..._intro() else ..._preview(result),
          if (_error != null && result != null) _errorText(),
        ],
      ),
      bottomNavigationBar: result == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: _busy || _chosen.isEmpty ? null : _save,
                  child: Text(
                    _busy
                        ? 'Menyimpan…'
                        : 'Simpan ${_chosen.length} sebagai draf',
                  ),
                ),
              ),
            ),
    );
  }

  Widget _errorText() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
    child: Text(_error!, style: const TextStyle(color: danger)),
  );

  /// Tombol pilih file di atas, agar pesan kesalahannya langsung terlihat.
  List<Widget> _intro() => [
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: FilledButton.icon(
        onPressed: _pick,
        icon: const Icon(Icons.upload_file),
        label: const Text('Pilih file Word (.docx)'),
      ),
    ),
    if (_error != null) _errorText(),
    const Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Text(
        'File dibaca di perangkat ini dan tidak diunggah. Hasilnya bisa '
        'diperiksa dulu sebelum disimpan.',
        style: TextStyle(color: muted, fontSize: 13, height: 1.5),
      ),
    ),
    Group(
      label: 'Cara menyiapkan file',
      children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Paling mudah memakai Template-NasehatKu.docx: klik tulisan '
            'abu-abu lalu ketik isinya.\n\n'
            'Untuk file Word sendiri:\n'
            '1. Judul paling atas (gaya Heading 1) menjadi nama topik.\n'
            '2. Setiap judul Heading 2 menjadi satu nasehat.\n'
            '3. Paragraf berhuruf Arab menjadi dalil. Paragraf sesudahnya '
            'menjadi artinya, lalu baris seperti "HR Bukhari" atau '
            '"(QS. At-Taubah: 103)" menjadi riwayat.\n'
            '4. Awali paragraf dengan "Artinya:", "Riwayat:", "Cerita:", '
            '"Penjelasan:", "Konteks:", atau "Yang bisa diamalkan:" untuk '
            'mengisi kolom itu.\n'
            '5. Gambar tidak ikut, jadi teks Arab harus berupa ketikan.',
            style: TextStyle(color: ink, height: 1.7),
          ),
        ),
      ],
    ),
  ];

  List<Widget> _preview(DocxImport result) {
    final topic = _existingTopic();
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
        child: Row(
          children: [
            const Icon(Icons.description_outlined, color: brown),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: ink, fontWeight: FontWeight.w500),
              ),
            ),
            TextButton(
              onPressed: _busy ? null : _pick,
              child: const Text('Ganti file'),
            ),
          ],
        ),
      ),
      if (result.images > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Text(
            'File ini berisi ${result.images} gambar. Gambar tidak ikut, '
            'termasuk teks Arab yang berupa gambar.',
            style: const TextStyle(color: muted, fontSize: 13, height: 1.5),
          ),
        ),
      if (result.guessedTitles)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text(
            'File ini tidak memakai Heading, jadi judul ditebak dari baris '
            'pendek atau yang ditebalkan. Periksa pembagiannya di bawah.',
            style: TextStyle(color: brown, fontSize: 13, height: 1.5),
          ),
        ),
      if (result.items.length == 1 && result.items.single.dalil.length > 3)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text(
            'Semua dalil masuk ke satu nasehat karena tidak ada judul yang '
            'dikenali. Tebalkan judul setiap bagian agar terpecah.',
            style: TextStyle(color: brown, fontSize: 13, height: 1.5),
          ),
        ),
      Group(
        label: 'Topik',
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              key: const Key('importTopic'),
              controller: _topic,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Nama topik',
                helperText: topic != null
                    ? 'Masuk ke topik "${topic.name}" yang sudah ada.'
                    : 'Topik baru akan dibuat.',
              ),
            ),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
        child: SectionLabel('Ditemukan ${result.items.length} nasehat'),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            for (final (i, item) in result.items.indexed)
              _itemCard(i, item, topic),
          ],
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Text(
          'Semua disimpan sebagai draf. Pembaca belum bisa melihatnya sampai '
          'Anda menerbitkannya.',
          style: TextStyle(color: muted, fontSize: 13, height: 1.5),
        ),
      ),
    ];
  }

  Widget _itemCard(int index, ImportedItem item, Topic? topic) {
    final chosen = _chosen.contains(index);
    final first = item.dalil.firstOrNull;
    final duplicate =
        topic != null &&
        widget.store
            .writtenIn(topic.id)
            .any((n) => n.title.toLowerCase() == item.title.toLowerCase());
    final notes = [
      if (duplicate) 'Judul ini sudah ada di topik tersebut.',
      ...item.warnings,
    ];
    void toggle() =>
        setState(() => chosen ? _chosen.remove(index) : _chosen.add(index));
    return RoundCard(
      onTap: _busy ? null : toggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(value: chosen, onChanged: _busy ? null : (_) => toggle()),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      item.title,
                      style: const TextStyle(
                        color: ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    item.dalil.isEmpty
                        ? 'Tanpa dalil'
                        : '${item.dalil.length} dalil',
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                  if (first != null && first.arabic.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        first.arabic,
                        textDirection: TextDirection.rtl,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 22,
                          height: 1.8,
                          color: ink,
                        ),
                      ),
                    ),
                  if (first != null && first.translation.isNotEmpty)
                    Text(
                      first.translation,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ink,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  for (final note in notes)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.info_outline,
                              size: 16,
                              color: brown,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              note,
                              style: const TextStyle(
                                color: brown,
                                fontSize: 13,
                              ),
                            ),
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
    );
  }
}
