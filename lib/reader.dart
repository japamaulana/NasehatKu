import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'store.dart';
import 'teacher.dart';
import 'theme.dart';
import 'widgets.dart';

/// Samakan dengan `version` di pubspec.yaml setiap rilis.
const appVersion = '1.0.2';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.store});

  final Store store;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  bool _grid = true;
  bool _searching = false;
  String _query = '';

  void _select(int tab) => setState(() {
    _tab = tab;
    _searching = false;
    _query = '';
  });

  void _toggleSearch() => setState(() {
    _searching = !_searching;
    _query = '';
  });

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        // Isi tetap terlihat di balik menu bawah yang melayang.
        extendBody: true,
        body: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: store,
            builder: (context, _) => ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 120),
              children: switch (_tab) {
                0 => _home(store),
                1 => _favorites(store),
                _ => _more(store),
              },
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Container(
            height: 64,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: line),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1F5F4337),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                _navItem(0, Icons.home_outlined, Icons.home, 'Beranda'),
                _navItem(1, Icons.bookmark_outline, Icons.bookmark, 'Favorit'),
                _navItem(2, Icons.more_horiz, Icons.more_horiz, 'Lainnya'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(int tab, IconData icon, IconData activeIcon, String label) {
    final active = _tab == tab;
    final color = active ? brown : muted;
    return Expanded(
      child: Semantics(
        selected: active,
        button: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => _select(tab),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(active ? activeIcon : icon, color: color),
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pageTitle(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
    child: Text(
      text,
      style: const TextStyle(
        color: ink,
        fontSize: 26,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _header(String title, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 16, 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: ink,
              fontSize: 19,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );

  /// Kapsul putih di atas: logo dan nama, atau kolom pencarian.
  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    child: Container(
      height: 56,
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: line),
      ),
      child: Row(
        children: _searching
            ? [
                const Icon(Icons.search, color: muted),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('search'),
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Cari topik atau judul',
                      filled: false,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup pencarian',
                  icon: const Icon(Icons.close),
                  onPressed: _toggleSearch,
                ),
              ]
            : [
                Image.asset(
                  'assets/images/logo.png',
                  width: 34,
                  height: 34,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'NasehatKu',
                    style: TextStyle(
                      color: ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Cari',
                  icon: const Icon(Icons.search, color: ink),
                  onPressed: _toggleSearch,
                ),
              ],
      ),
    ),
  );

  List<Widget> _home(Store store) {
    if (store.loading) {
      return [
        _topBar(),
        const Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_searching) return [_topBar(), ..._results(store)];
    final last = store.lastRead;
    final topics = store.search('');
    return [
      _topBar(),
      if (last != null) _continueCard(store, last),
      _header('Topik', trailing: topics.isEmpty ? null : _viewToggle()),
      if (topics.isEmpty)
        EmptyNote(
          store.failed
              ? 'Nasehat belum bisa dimuat. Periksa koneksi lalu buka ulang aplikasi.'
              : 'Belum ada nasehat yang diterbitkan.',
          icon: store.failed
              ? Icons.cloud_off_outlined
              : Icons.menu_book_outlined,
        )
      else if (_grid)
        _topicGrid(store, topics)
      else
        _topicList(store, topics),
    ];
  }

  List<Widget> _results(Store store) {
    final found = store.search(_query);
    final q = normalize(_query);
    final entries = store.published
        .where((n) => normalize(n.searchText).contains(q))
        .toList();
    if (found.isEmpty && entries.isEmpty) {
      return [
        EmptyNote(
          'Tidak ada yang cocok dengan "$_query".',
          icon: Icons.search_off,
        ),
      ];
    }
    return [
      if (found.isNotEmpty) ...[_header('Topik'), _topicList(store, found)],
      if (entries.isNotEmpty) ...[
        _header('Nasehat'),
        CardList([
          for (final n in entries) NasehatTile(store: store, nasehat: n),
        ]),
      ],
    ];
  }

  Widget _continueCard(Store store, Nasehat last) {
    final topic = store.topic(last.topicId);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Stack(
          children: [
            if (topic != null && topic.arabic.isNotEmpty)
              Positioned(
                right: 18,
                top: 4,
                child: ExcludeSemantics(
                  child: Text(
                    topic.arabic,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 40,
                      color: Color(0x3374574A),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Terakhir dibaca',
                    style: TextStyle(
                      color: ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    last.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: ink, height: 1.4),
                  ),
                  if (topic != null)
                    Text(
                      topic.name,
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: brownDark,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () =>
                        open(context, DetailPage(store: store, nasehat: last)),
                    child: const Text('Lanjutkan'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _viewToggle() => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: sand,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _viewButton(false, Icons.view_list_outlined, 'Tampilan daftar'),
        _viewButton(true, Icons.grid_view, 'Tampilan kotak'),
      ],
    ),
  );

  Widget _viewButton(bool grid, IconData icon, String tooltip) {
    final active = _grid == grid;
    return IconButton(
      tooltip: tooltip,
      isSelected: active,
      // Ukuran sentuh 48dp, juga di web desktop yang bawaannya lebih rapat.
      visualDensity: VisualDensity.standard,
      style: IconButton.styleFrom(
        backgroundColor: active ? Colors.white : Colors.transparent,
        foregroundColor: active ? ink : muted,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: Icon(icon, size: 20),
      onPressed: () => setState(() => _grid = grid),
    );
  }

  Widget _topicList(Store store, List<Topic> topics) => CardList([
    for (final (i, t) in topics.indexed)
      ListRow(
        number: i + 1,
        title: t.name,
        subtitle: '${store.inTopic(t.id).length} nasehat',
        arabic: t.arabic,
        divider: false,
        onTap: () => open(context, TopicPage(store: store, topic: t)),
      ),
  ]);

  Widget _topicGrid(Store store, List<Topic> topics) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: LayoutBuilder(
      builder: (context, box) {
        const gap = 12.0;
        final width = (box.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final t in topics)
              SizedBox(width: width, child: _topicCard(store, t)),
          ],
        );
      },
    ),
  );

  Widget _topicCard(Store store, Topic t) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: line),
      borderRadius: BorderRadius.circular(18),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => open(context, TopicPage(store: store, topic: t)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 52,
              child: t.arabic.isNotEmpty
                  ? Text(
                      t.arabic,
                      textDirection: TextDirection.rtl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 30,
                        height: 1.5,
                        color: brown,
                      ),
                    )
                  : CircleAvatar(
                      radius: 22,
                      backgroundColor: sand,
                      child: Text(
                        t.name.characters.first.toUpperCase(),
                        style: const TextStyle(
                          color: brown,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 10),
            Text(
              t.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: ink,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              '${store.inTopic(t.id).length} nasehat',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
      ),
    ),
  );

  List<Widget> _more(Store store) => [
    _pageTitle('Lainnya'),
    Group(
      label: 'Tampilan',
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Ukuran huruf Arab',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 12),
              ArabicSizePicker(store: store),
              const SizedBox(height: 8),
              Text(
                'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: Store.arabicSizes[store.arabicSize],
                  height: 1.8,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
    Group(
      label: 'Mubaligh',
      children: [
        ListTile(
          leading: const Icon(Icons.edit_note, color: brown),
          title: Text(
            store.isTeacher ? 'Halaman mubaligh' : 'Masuk sebagai mubaligh',
          ),
          subtitle: Text(
            store.isTeacher
                ? store.account.email
                : 'Untuk menulis dan menerbitkan nasehat',
          ),
          trailing: const Icon(Icons.chevron_right, color: muted),
          onTap: () => open(context, TeacherGate(store: store)),
        ),
      ],
    ),
    Group(
      label: 'Tentang',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(
            children: [
              Image.asset(
                'assets/images/logo.png',
                width: 52,
                height: 52,
                excludeFromSemantics: true,
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NasehatKu',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Official Desa Wadas',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Text(
            'Aplikasi ini dibangun untuk membantu para pengurus dalam membuat '
            'tema dan isi nasehat, sebagai basiron wa nadziron kepada '
            'satu-satunya jamaah.',
            style: TextStyle(color: muted, fontSize: 13, height: 1.6),
          ),
        ),
      ],
    ),
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          const Text(
            'Versi $appVersion',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: muted,
              textStyle: const TextStyle(
                fontFamily: 'Poppins',
                fontSize: 12,
                decoration: TextDecoration.underline,
              ),
            ),
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'NasehatKu',
              applicationVersion: 'Versi $appVersion',
              applicationIcon: Padding(
                padding: const EdgeInsets.all(12),
                child: Image.asset(
                  'assets/images/logo.png',
                  width: 72,
                  height: 72,
                  excludeFromSemantics: true,
                ),
              ),
              applicationLegalese: '© Dewa – Official Desa Wadas',
            ),
            child: const Text('Lisensi perangkat lunak'),
          ),
        ],
      ),
    ),
  ];

  List<Widget> _favorites(Store store) => [
    _pageTitle('Favorit'),
    if (store.favorites.isEmpty)
      const EmptyNote(
        'Belum ada favorit.\nTekan ikon simpan pada nasehat untuk menyimpannya.',
        icon: Icons.bookmark_outline,
      )
    else ...[
      const SizedBox(height: 8),
      CardList([
        for (final n in store.favorites) NasehatTile(store: store, nasehat: n),
      ]),
    ],
  ];
}

class TopicPage extends StatelessWidget {
  const TopicPage({super.key, required this.store, required this.topic});

  final Store store;
  final Topic topic;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(topic.name)),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final entries = store.inTopic(topic.id);
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 24),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  if (topic.arabic.isNotEmpty)
                    Text(
                      topic.arabic,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 40,
                        height: 1.6,
                        color: ink,
                      ),
                    ),
                  Text(
                    topic.name,
                    style: const TextStyle(
                      color: brownDark,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${entries.length} nasehat',
                    style: const TextStyle(color: muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (entries.isEmpty)
              const EmptyNote('Belum ada nasehat di topik ini.')
            else
              CardList([
                for (final (i, n) in entries.indexed)
                  NasehatTile(
                    store: store,
                    nasehat: n,
                    showTopic: false,
                    number: i + 1,
                  ),
              ]),
          ],
        );
      },
    ),
  );
}

/// Baris nasehat: judul, topik, dan tombol simpan. Isinya baru tampil saat dibuka.
class NasehatTile extends StatelessWidget {
  const NasehatTile({
    super.key,
    required this.store,
    required this.nasehat,
    this.showTopic = true,
    this.number,
  });

  final Store store;
  final Nasehat nasehat;
  final bool showTopic;

  /// Nomor urut di dalam topik; kosong di daftar lintas topik.
  final int? number;

  @override
  Widget build(BuildContext context) {
    final n = nasehat;
    final saved = store.isFavorite(n.id);
    final topic = showTopic ? store.topic(n.topicId)?.name : null;
    return InkWell(
      onTap: () => open(context, DetailPage(store: store, nasehat: n)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(number == null ? 16 : 8, 12, 4, 12),
        child: Row(
          children: [
            if (number != null) ...[
              NumberBadge(number!),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                  if (topic != null)
                    Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: sand,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        topic,
                        style: const TextStyle(
                          color: accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: saved ? 'Hapus dari favorit' : 'Simpan ke favorit',
              color: saved ? brown : muted,
              icon: Icon(saved ? Icons.bookmark : Icons.bookmark_outline),
              onPressed: () => store.toggleFavorite(n.id),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dipakai pembaca, dan mubaligh sebagai pratinjau sebelum terbit.
class DetailPage extends StatefulWidget {
  const DetailPage({
    super.key,
    required this.store,
    required this.nasehat,
    this.preview = false,
  });

  final Store store;
  final Nasehat nasehat;
  final bool preview;

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  @override
  void initState() {
    super.initState();
    if (widget.preview) return;
    // Ditunda agar pendengar Store tidak dibangun ulang di tengah build.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.store.markRead(widget.nasehat.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.nasehat;
    final store = widget.store;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.preview
              ? 'Pratinjau'
              : store.topic(n.topicId)?.name ?? 'Nasehat',
        ),
        actions: [
          if (n.hasArabic)
            IconButton(
              tooltip: 'Ukuran huruf Arab',
              icon: const Icon(Icons.format_size),
              onPressed: () => store.setArabicSize(
                (store.arabicSize + 1) % Store.arabicSizes.length,
              ),
            ),
          if (!widget.preview)
            ListenableBuilder(
              listenable: store,
              builder: (context, _) {
                final saved = store.isFavorite(n.id);
                return IconButton(
                  tooltip: saved ? 'Hapus dari favorit' : 'Simpan ke favorit',
                  icon: Icon(saved ? Icons.bookmark : Icons.bookmark_outline),
                  onPressed: () => store.toggleFavorite(n.id),
                );
              },
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Text(
                n.title,
                style: const TextStyle(
                  color: brownDark,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ),
            for (final (i, d) in n.dalil.indexed)
              _dalilCard(store, d, i + 1, n.dalil.length),
            ..._section('Penjelasan', n.explanation),
            ..._section('Konteks', n.context),
            ..._section('Yang bisa diamalkan', n.practice),
          ],
        ),
      ),
    );
  }

  /// Kartu satu dalil; diberi nomor jika dalilnya lebih dari satu.
  Widget _dalilCard(Store store, Dalil d, int number, int count) => Container(
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
    decoration: BoxDecoration(
      color: sand,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (count > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: SectionLabel('Dalil $number'),
          ),
        if (d.arabic.isNotEmpty)
          Text(
            d.arabic,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: Store.arabicSizes[store.arabicSize],
              height: 2,
              color: ink,
            ),
          ),
        if (d.translation.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: d.arabic.isEmpty ? 0 : 10),
            child: Text(
              d.translation,
              style: const TextStyle(color: ink, fontSize: 15, height: 1.7),
            ),
          ),
        if (d.source.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              d.source,
              style: const TextStyle(
                color: brown,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        if (d.story.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(color: Color(0xFFE3D3BC)),
          ),
          const SectionLabel('Cerita'),
          const SizedBox(height: 6),
          Text(
            d.story,
            style: const TextStyle(color: ink, fontSize: 15, height: 1.75),
          ),
        ],
      ],
    ),
  );

  List<Widget> _section(String title, String body) => body.isEmpty
      ? const []
      : [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel(title),
                const SizedBox(height: 8),
                Text(
                  body,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 15,
                    height: 1.75,
                  ),
                ),
              ],
            ),
          ),
          const Divider(indent: 20, endIndent: 20),
        ];
}

/// Tiga pilihan ukuran huruf Arab, tersimpan di perangkat.
class ArabicSizePicker extends StatelessWidget {
  const ArabicSizePicker({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => SegmentedButton<int>(
    showSelectedIcon: false,
    style: SegmentedButton.styleFrom(
      selectedBackgroundColor: sand,
      selectedForegroundColor: brownDark,
      side: const BorderSide(color: line),
    ),
    segments: const [
      ButtonSegment(value: 0, label: Text('Kecil')),
      ButtonSegment(value: 1, label: Text('Sedang')),
      ButtonSegment(value: 2, label: Text('Besar')),
    ],
    selected: {store.arabicSize},
    onSelectionChanged: (v) => store.setArabicSize(v.single),
  );
}
