import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const PhotoEditorApp());

const _purple = Color(0xFF9B5CFF);
const _bg = Color(0xFF09080D);

class PhotoEditorApp extends StatelessWidget {
  const PhotoEditorApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'PH PHOTO EDITOR',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: _bg,
          colorScheme: const ColorScheme.dark(primary: _purple, secondary: Color(0xFFC7A0FF), surface: Color(0xFF17141F)),
        ),
        home: const EditorHome(),
      );
}

class EditStyle {
  final int id;
  final String category;
  final String name;
  final int preset;
  const EditStyle(this.id, this.category, this.name, this.preset);
}

const Map<String, int> _categoryCounts = {
  'Cinematic Portrait': 100, 'AI Face Enhancement': 50, 'Anime & Manga': 80,
  '3D Cartoon': 60, 'DSLR Photography': 50, 'Luxury Fashion': 60,
  'Instagram Viral Edits': 100, 'Trending Reels Covers': 50, 'Royal King & Queen': 50,
  'Black & White': 50, 'Vintage & Retro': 50, 'Neon & Cyberpunk': 50,
  'Professional Studio': 50, 'Wedding & Couple': 50, 'Background Replacement': 50,
  'Fantasy & Superhero': 50,
};
const _moods = ['Noir', 'Golden Hour', 'Dream Glow', 'Soft Focus', 'Moody', 'Rose Gold', 'Violet Haze', 'Film Grain', 'Editorial', 'Sunset'];

List<EditStyle> _buildStyles() {
  final out = <EditStyle>[];
  var id = 0;
  for (final entry in _categoryCounts.entries) {
    for (var i = 0; i < entry.value; i++) {
      out.add(EditStyle(id, entry.key, '${_moods[i % _moods.length]} ${i ~/ _moods.length + 1}', i % 10));
      id++;
    }
  }
  return out;
}
final _styles = _buildStyles();

Uint8List _render(Map<String, Object> input) {
  final source = img.decodeImage(input['bytes'] as Uint8List);
  if (source == null) throw const FormatException('Could not read this image. Try another photo.');
  final image = img.bakeOrientation(source);
  final preset = input['preset'] as int;
  final w = image.width;
  final h = image.height;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = image.getPixel(x, y);
      var r = p.r.toDouble(); var g = p.g.toDouble(); var b = p.b.toDouble();
      final lum = .299 * r + .587 * g + .114 * b;
      switch (preset) {
        case 0: // cinematic teal shadows and warm highlights
          r = r * 1.08 + 5; g = g * .99 + 2; b = b * .91 + 7;
          if (lum < 105) { g += 5; b += 10; } else { r += 7; }
          break;
        case 1: // natural face-friendly gentle lift
          r = r * 1.055 + 4; g = g * 1.035 + 4; b = b * 1.02 + 4;
          break;
        case 2: // vibrant illustration-like color
          r = (r - 128) * 1.2 + 128; g = (g - 128) * 1.2 + 128; b = (b - 128) * 1.2 + 128;
          break;
        case 3: // bright 3D pop
          r = r * 1.12 + 5; g = g * 1.1 + 4; b = b * 1.08 + 4;
          break;
        case 4: // crisp DSLR
          r = (r - 128) * 1.14 + 128; g = (g - 128) * 1.14 + 128; b = (b - 128) * 1.14 + 128;
          break;
        case 5: // fashion warm contrast
          r = r * 1.1 + 8; g = g * 1.02 + 3; b = b * .98;
          break;
        case 6: // social pop
          r = r * 1.12 + 5; g = g * 1.06 + 3; b = b * 1.1 + 4;
          break;
        case 7: // cover lift
          r = r * 1.1 + 8; g = g * 1.06 + 6; b = b * 1.04 + 8;
          break;
        case 8: // royal rich tones
          r = r * 1.1 + 5; g = g * 1.02; b = b * .94;
          break;
        case 9: // monochrome
          r = lum; g = lum; b = lum;
          break;
      }
      // Small, deterministic variations make each of the 1,000 catalog entries distinct.
      final variation = ((input['id'] as int) % 10) - 4.5;
      final contrast = 1 + (((input['id'] as int) % 7) - 3) * .012;
      r = (r - 128) * contrast + 128 + variation;
      g = (g - 128) * contrast + 128 + variation * .45;
      b = (b - 128) * contrast + 128 - variation * .3;
      image.setPixelRgba(x, y, r.round().clamp(0, 255), g.round().clamp(0, 255), b.round().clamp(0, 255), p.a.toInt());
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 94));
}

class EditorHome extends StatefulWidget {
  const EditorHome({super.key});
  @override
  State<EditorHome> createState() => _EditorHomeState();
}

class _EditorHomeState extends State<EditorHome> {
  final _picker = ImagePicker();
  final _search = TextEditingController();
  Uint8List? _original, _edited;
  String? _savedPath;
  String _category = 'All';
  String _query = '';
  bool _busy = false, _showOriginal = false, _favoritesOnly = false;
  Set<int> _favorites = {};
  int? _activeStyle;
  final List<int> _recent = [];

  @override
  void initState() { super.initState(); _loadFavorites(); }
  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() => _favorites = (prefs.getStringList('favorites') ?? []).map(int.parse).toSet());
  }
  Future<void> _toggleFavorite(EditStyle style) async {
    setState(() => _favorites.contains(style.id) ? _favorites.remove(style.id) : _favorites.add(style.id));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('favorites', _favorites.map((e) => e.toString()).toList());
  }
  Future<void> _pick(ImageSource source) async {
    try {
      final file = await _picker.pickImage(source: source, imageQuality: 100);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() { _original = bytes; _edited = null; _savedPath = null; _activeStyle = null; });
    } catch (e) { _message('Could not open photo: $e'); }
  }
  Future<void> _apply(EditStyle style) async {
    if (_original == null) { _message('Choose a photo first.'); return; }
    setState(() { _busy = true; _activeStyle = style.id; _showOriginal = false; });
    try {
      final rendered = await compute(_render, {'bytes': _original!, 'preset': style.preset, 'id': style.id});
      if (!mounted) return;
      setState(() { _edited = rendered; _busy = false; _savedPath = null; _recent.remove(style.id); _recent.insert(0, style.id); if (_recent.length > 10) _recent.removeLast(); });
    } catch (e) { if (mounted) { setState(() => _busy = false); _message('Edit failed: $e'); } }
  }
  Future<void> _save() async {
    final bytes = _edited;
    if (bytes == null) { _message('Apply a style before saving.'); return; }
    setState(() => _busy = true);
    try {
      await Gal.putImageBytes(bytes, name: 'ph_photo_${DateTime.now().millisecondsSinceEpoch}.jpg');
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/ph_photo_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await file.writeAsBytes(bytes, flush: true);
      if (mounted) setState(() { _busy = false; _savedPath = file.path; });
      _message('Saved to your gallery.');
    } catch (e) { if (mounted) setState(() => _busy = false); _message('Unable to save. Check photo permissions: $e'); }
  }
  Future<void> _share() async {
    final bytes = _edited;
    if (bytes == null) { _message('Apply a style before sharing.'); return; }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/ph_photo_share.jpg');
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(file.path)], text: 'Edited with PH PHOTO EDITOR');
  }
  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  @override
  Widget build(BuildContext context) {
    final filtered = _styles.where((s) => (_category == 'All' || s.category == _category) && (!_favoritesOnly || _favorites.contains(s.id)) && ('${s.category} ${s.name}'.toLowerCase().contains(_query.toLowerCase()))).toList();
    final displayed = _query.isEmpty && _category == 'All' && !_favoritesOnly
        ? [..._recent.map((id) => _styles[id]), ...filtered.where((s) => !_recent.contains(s.id))]
        : filtered;
    return Scaffold(
      body: SafeArea(child: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: _header()),
        SliverToBoxAdapter(child: _photoPanel()),
        SliverToBoxAdapter(child: _tools()),
        SliverToBoxAdapter(child: _catalogHeader()),
        SliverToBoxAdapter(child: _categoryChips()),
        SliverPadding(padding: const EdgeInsets.fromLTRB(18, 8, 18, 28), sliver: displayed.isEmpty
            ? const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(28), child: Center(child: Text('No styles found'))))
            : SliverGrid.builder(gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.5), itemCount: displayed.length, itemBuilder: (context, index) => _styleCard(displayed[index]))),
      ])),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _pick(ImageSource.gallery), backgroundColor: _purple, icon: const Icon(Icons.add_photo_alternate), label: const Text('Add photo')),
    );
  }

  Widget _header() => Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 18), child: Row(children: [
    Container(width: 42, height: 42, decoration: BoxDecoration(gradient: const LinearGradient(colors: [_purple, Color(0xFF5423AD)]), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.auto_awesome, color: Colors.white)),
    const SizedBox(width: 12), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('PH PHOTO EDITOR', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.1, fontSize: 16)), SizedBox(height: 3), Text('Your creative studio · works offline', style: TextStyle(color: Colors.white54, fontSize: 12))])),
    IconButton(onPressed: () => setState(() => _favoritesOnly = !_favoritesOnly), icon: Icon(_favoritesOnly ? Icons.favorite : Icons.favorite_border, color: _favoritesOnly ? Colors.pinkAccent : Colors.white70)),
  ]));

  Widget _photoPanel() => Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: GestureDetector(
    onLongPressStart: (_) => setState(() => _showOriginal = true), onLongPressEnd: (_) => setState(() => _showOriginal = false),
    onTap: _original == null ? () => _pick(ImageSource.gallery) : null,
    child: Container(height: 310, width: double.infinity, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: const Color(0xFF17141F), borderRadius: BorderRadius.circular(26), border: Border.all(color: Colors.white.withOpacity(.08))),
      child: Stack(fit: StackFit.expand, children: [
        if (_original != null) Image.memory(_showOriginal ? _original! : (_edited ?? _original!), fit: BoxFit.cover)
        else Container(decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF241A35), Color(0xFF111018)])), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Container(width: 70, height: 70, decoration: BoxDecoration(color: _purple.withOpacity(.18), shape: BoxShape.circle), child: const Icon(Icons.add_a_photo_outlined, size: 31, color: Color(0xFFC7A0FF))), const SizedBox(height: 14), const Text('Start with a photo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)), const SizedBox(height: 6), const Text('Tap to choose from your gallery', style: TextStyle(color: Colors.white54))])),
        if (_original != null) Positioned(top: 14, left: 14, child: _badge(_showOriginal ? 'ORIGINAL' : (_edited == null ? 'READY TO EDIT' : 'PREVIEW'))),
        if (_edited != null) Positioned(top: 12, right: 12, child: IconButton.filledTonal(onPressed: () => setState(() => _showOriginal = !_showOriginal), icon: const Icon(Icons.compare, color: Colors.white), tooltip: 'Toggle original / edited')),
        if (_busy) Container(color: Colors.black54, child: const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [CircularProgressIndicator(color: _purple), SizedBox(height: 12), Text('Creating your look…')]))),
        if (_original != null && !_busy) Positioned(bottom: 12, left: 12, child: _badge('Hold photo to compare')),
      ])),
  ));
  Widget _badge(String text) => Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7), decoration: BoxDecoration(color: Colors.black.withOpacity(.62), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white24)), child: Text(text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: .6)));

  Widget _tools() => Padding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 8), child: Row(children: [
    Expanded(child: _toolButton(Icons.photo_library_outlined, 'Choose', () => _pick(ImageSource.gallery))),
    const SizedBox(width: 9), Expanded(child: _toolButton(Icons.camera_alt_outlined, 'Camera', () => _pick(ImageSource.camera))),
    const SizedBox(width: 9), Expanded(child: _toolButton(Icons.save_alt, 'Save', _save)),
    const SizedBox(width: 9), Expanded(child: _toolButton(Icons.ios_share, 'Share', _share)),
  ]));
  Widget _toolButton(IconData icon, String label, VoidCallback action) => OutlinedButton(onPressed: _busy ? null : action, style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 11), foregroundColor: Colors.white, side: BorderSide(color: Colors.white.withOpacity(.12)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))), child: Column(children: [Icon(icon, size: 19, color: const Color(0xFFC7A0FF)), const SizedBox(height: 4), Text(label, style: const TextStyle(fontSize: 11))]));

  Widget _catalogHeader() => Padding(padding: const EdgeInsets.fromLTRB(20, 24, 20, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [const Expanded(child: Text('Explore styles', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 21))), Text('${_styles.length} styles', style: const TextStyle(color: Color(0xFFC7A0FF), fontSize: 12, fontWeight: FontWeight.w700))]),
    const SizedBox(height: 12),
    TextField(controller: _search, onChanged: (v) => setState(() => _query = v), decoration: InputDecoration(hintText: 'Search cinematic, vintage, noir…', prefixIcon: const Icon(Icons.search), filled: true, fillColor: const Color(0xFF17141F), contentPadding: EdgeInsets.zero, border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none))),
  ]));
  Widget _categoryChips() => SizedBox(height: 48, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 18), children: [
    _chip('All'), ..._categoryCounts.keys.map(_chip),
  ]));
  Widget _chip(String name) => Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(name), selected: _category == name, onSelected: (_) => setState(() => _category = name), selectedColor: _purple.withOpacity(.28), backgroundColor: const Color(0xFF17141F), side: BorderSide(color: _category == name ? _purple.withOpacity(.6) : Colors.white12), labelStyle: TextStyle(color: _category == name ? Colors.white : Colors.white70, fontSize: 11)));
  Widget _styleCard(EditStyle style) {
    final selected = _activeStyle == style.id;
    final hue = (style.id * 37) % 360;
    return InkWell(onTap: _busy ? null : () => _apply(style), borderRadius: BorderRadius.circular(18), child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [HSLColor.fromAHSL(1, hue.toDouble(), .48, .24).toColor(), HSLColor.fromAHSL(1, (hue + 62).toDouble(), .45, .11).toColor()]), border: Border.all(color: selected ? _purple : Colors.white.withOpacity(.09), width: selected ? 1.5 : 1)), child: Stack(children: [
      Positioned(right: -16, top: -20, child: Icon(Icons.auto_awesome, size: 90, color: Colors.white.withOpacity(.055))),
      Padding(padding: const EdgeInsets.all(13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), decoration: BoxDecoration(color: Colors.black.withOpacity(.23), borderRadius: BorderRadius.circular(8)), child: Text(style.category, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, color: Colors.white70))),
        const SizedBox(height: 7), Text(style.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 4), Row(children: [Text(selected ? 'Applied' : 'Tap to apply', style: TextStyle(fontSize: 10, color: selected ? const Color(0xFFD8B8FF) : Colors.white54)), const Spacer(), InkWell(onTap: () => _toggleFavorite(style), child: Icon(_favorites.contains(style.id) ? Icons.favorite : Icons.favorite_border, color: _favorites.contains(style.id) ? Colors.pinkAccent : Colors.white70, size: 18))]),
      ])),
    ])));
  }
}
