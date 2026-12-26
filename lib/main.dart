import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'catalog.dart';
import 'config.dart';
import 'sticker_art.dart';

void main() => runApp(const WispStickerApp());

const bg = Color(0xFF0B1026);
const card = Color(0xFF171E42);
const blue = Color(0xFF2D9CDB);
const purple = Color(0xFF9B51E0);

/// Busca sem acento e sem maiuscula: "dezembro", "acai" e "naruto"
/// acham o pacote mesmo se a pessoa digitar diferente.
String _norm(String s) {
  var out = s.trim().toLowerCase();
  const map = {
    'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'é': 'e', 'ê': 'e',
    'í': 'i', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ú': 'u', 'ç': 'c',
  };
  map.forEach((k, v) => out = out.replaceAll(k, v));
  return out;
}

class WispStickerApp extends StatelessWidget {
  const WispStickerApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WispSticker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(primary: blue, secondary: purple, surface: card),
        appBarTheme: const AppBarTheme(backgroundColor: bg, elevation: 0),
      ),
      home: const Gate(),
    );
  }
}

/// Conta local no aparelho: e-mail + senha so em hash com sal.
/// O app inteiro funciona no celular.
class LocalAccount {
  static String _hash(String salt, String password) {
    List<int> bytes = utf8.encode('$salt:$password');
    for (var i = 0; i < 10000; i++) {
      bytes = Uint8List.fromList(sha256.convert(bytes).bytes);
    }
    return base64Encode(bytes);
  }

  static Future<Map<String, dynamic>> _all(SharedPreferences p) async {
    try {
      return Map<String, dynamic>.from(jsonDecode(p.getString('localAccounts') ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  static Future<bool> exists(String email) async {
    final p = await SharedPreferences.getInstance();
    return (await _all(p)).containsKey(email);
  }

  static Future<void> create(String email, String password) async {
    final p = await SharedPreferences.getInstance();
    final all = await _all(p);
    final rnd = math.Random.secure();
    final salt = base64Encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
    all[email] = {'salt': salt, 'hash': _hash(salt, password), 'createdAt': DateTime.now().millisecondsSinceEpoch};
    await p.setString('localAccounts', jsonEncode(all));
  }

  static Future<bool> check(String email, String password) async {
    final p = await SharedPreferences.getInstance();
    final rec = (await _all(p))[email];
    if (rec is! Map) return false;
    return rec['hash'] == _hash(rec['salt'].toString(), password);
  }

  static Future<void> startSession(String email) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('localEmail', email);
    await p.setBool('isOwner', email == WispConfig.ownerEmail);
  }

  static Future<String> currentEmail() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('localEmail') ?? '';
  }
}

/// Pacotes com imagens reais guardados no aparelho:
/// os do dono (painel) e os criados pela pessoa (privados).
/// As imagens ja ficam quadradas 512x512 nos arquivos internos
/// do app, entao nao somem se a foto original sair da galeria.
class LocalPacks {
  static const ownerKey = 'ownerPacks';
  static const mineKey = 'myPacks';

  static Future<List<Map<String, dynamic>>> _raw(String key) async {
    final p = await SharedPreferences.getInstance();
    try {
      return (jsonDecode(p.getString(key) ?? '[]') as List)
          .map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveRaw(String key, List<Map<String, dynamic>> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(key, jsonEncode(list));
  }

  static StickerPack _toPack(Map<String, dynamic> m, {required bool owner}) {
    return StickerPack(
      id: m['id'].toString(),
      name: m['name'].toString(),
      category: (m['category'] ?? (owner ? 'Anime' : 'Meus pacotes')).toString(),
      motif: 'star',
      colors: const [blue, purple],
      phrases: const [],
      author: owner ? 'Benny' : 'Voce',
      builtin: false,
      imageFiles: ((m['files'] as List?) ?? []).map((e) => e.toString()).toList(),
      whiteOutline: m['whiteOutline'] != false,
      imagesProcessed: true,
    );
  }

  static Future<List<StickerPack>> load(String key, {required bool owner}) async {
    final list = await _raw(key);
    return list.map((m) => _toPack(m, owner: owner)).toList();
  }

  /// Processa as imagens escolhidas (quadradas 512, contorno branco
  /// opcional), guarda nos arquivos do app e registra o pacote.
  static Future<StickerPack> create({
    required String key,
    required bool owner,
    required String name,
    required String category,
    required List<String> sources,
    required bool whiteOutline,
  }) async {
    final id = '${owner ? 'dono' : 'meu'}-${DateTime.now().millisecondsSinceEpoch}';
    final base = await _filesDir();
    if (base.isEmpty) throw Exception('Nao achei a pasta do app.');
    final dir = Directory('$base/pacotes/$id');
    await dir.create(recursive: true);
    final files = <String>[];
    for (int i = 0; i < sources.length; i++) {
      final png = await _photoSquarePng(sources[i], whiteOutline: whiteOutline);
      final file = File('${dir.path}/s${i.toString().padLeft(2, '0')}.png');
      await file.writeAsBytes(png);
      files.add(file.path);
    }
    final record = {
      'id': id,
      'name': name,
      'category': category,
      'files': files,
      'whiteOutline': whiteOutline,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    };
    final list = await _raw(key);
    list.insert(0, record);
    await _saveRaw(key, list);
    return _toPack(record, owner: owner);
  }

  static Future<void> remove(String key, String id) async {
    final list = await _raw(key);
    list.removeWhere((m) => m['id'] == id);
    await _saveRaw(key, list);
    final base = await _filesDir();
    if (base.isNotEmpty) {
      final dir = Directory('$base/pacotes/$id');
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  }
}

class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  bool loading = true;
  bool logged = false;
  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final p = await SharedPreferences.getInstance();
    setState(() {
      logged = (p.getString('localEmail') ?? '').isNotEmpty;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return logged ? const Home() : Login(onDone: _check);
  }
}

Widget gradButton(String label, VoidCallback? onTap, {IconData? icon}) {
  return Container(
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [blue, purple]),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[Icon(icon, color: Colors.white), const SizedBox(width: 8)],
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
          ]),
        ),
      ),
    ),
  );
}

InputDecoration fieldDeco(String label, IconData icon, {Widget? suffix}) {
  return InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: blue),
    suffixIcon: suffix,
    filled: true,
    fillColor: card,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
  );
}

class Login extends StatefulWidget {
  final VoidCallback onDone;
  const Login({super.key, required this.onDone});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController();
  final pass = TextEditingController();
  bool show = false;
  bool register = true;
  bool busy = false;
  String? error;

  Future<void> _go() async {
    final mail = email.text.trim().toLowerCase();
    final password = pass.text;
    if (!mail.contains('@') || !mail.contains('.')) {
      setState(() => error = 'Coloca um e-mail valido.');
      return;
    }
    if (password.length < 4) {
      setState(() => error = 'A senha precisa de pelo menos 4 caracteres.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      if (register) {
        if (await LocalAccount.exists(mail)) {
          setState(() => error = 'Essa conta ja existe neste aparelho. Entra com sua senha.');
          return;
        }
        await LocalAccount.create(mail, password);
      } else {
        if (!await LocalAccount.exists(mail)) {
          setState(() => error = 'Conta nao achada neste aparelho. Cria uma conta pra entrar.');
          return;
        }
        if (!await LocalAccount.check(mail, password)) {
          setState(() => error = 'E-mail ou senha errados.');
          return;
        }
      }
      await LocalAccount.startSession(mail);
      widget.onDone();
    } catch (_) {
      setState(() => error = 'Nao deu agora. Tenta de novo daqui a pouco.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 36),
          const Text('</> WispSticker', style: TextStyle(color: blue, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          const Text('WispSticker', style: TextStyle(fontSize: 42, fontWeight: FontWeight.w900, color: blue)),
          const Text('Pacotes de figurinhas pra galera, direto no seu WhatsApp.',
              style: TextStyle(fontSize: 16, color: Colors.white70)),
          const Text('by: Benny', style: TextStyle(color: Colors.white54)),
          const SizedBox(height: 32),
          Text(register ? 'Criar conta' : 'Entrar', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: fieldDeco('E-mail', Icons.mail_outline)),
          const SizedBox(height: 14),
          TextField(
            controller: pass,
            obscureText: !show,
            decoration: fieldDeco('Senha', Icons.lock_outline,
                suffix: IconButton(
                  icon: Icon(show ? Icons.visibility : Icons.visibility_off, color: blue),
                  onPressed: () => setState(() => show = !show),
                )),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error!, style: const TextStyle(color: Colors.orangeAccent)),
          ],
          const SizedBox(height: 20),
          gradButton(busy ? 'Aguarda...' : (register ? 'Criar conta' : 'Entrar'), busy ? null : _go, icon: Icons.login),
          TextButton(
            onPressed: () => setState(() { register = !register; show = false; error = null; }),
            child: Text(register ? 'Ja tenho conta, entrar' : 'Criar conta nova'),
          ),
          const Text('Sua conta fica guardada neste aparelho.',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 13)),
        ]),
      ),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<StickerPack> packs = List.of(builtinPacks);
  List<StickerPack> mine = [];
  String query = '';
  String category = 'Tudo';
  bool isOwner = false;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final mail = await LocalAccount.currentEmail();
    isOwner = (p.getBool('isOwner') ?? false) || mail == WispConfig.ownerEmail;
    mine = await LocalPacks.load(LocalPacks.mineKey, owner: false);
    // Pacotes que o dono adicionou com imagens reais entram no
    // catalogo deste aparelho, na frente, e a busca acha pelo nome.
    final ownerPacks = await LocalPacks.load(LocalPacks.ownerKey, owner: true);
    packs = [...ownerPacks, ...builtinPacks];
    if (mounted) setState(() => loading = false);
  }

  List<String> get categories {
    final set = <String>{'Tudo', 'Meus pacotes'};
    for (final p in packs) set.add(p.category);
    return set.toList();
  }

  List<StickerPack> get visible {
    var list = category == 'Meus pacotes' ? mine : packs;
    if (category != 'Tudo' && category != 'Meus pacotes') {
      list = list.where((p) => p.category == category).toList();
    }
    final q = _norm(query);
    if (q.isNotEmpty) {
      final seen = <String>{};
      list = [...mine, ...packs]
          .where((p) => seen.add(p.id))
          .where((p) =>
              _norm(p.name).contains(q) ||
              _norm(p.category).contains(q) ||
              _norm(p.id).contains(q) ||
              p.phrases.any((f) => _norm(f).contains(q)))
          .toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final total = packs.fold<int>(0, (a, p) => a + p.count);
    return Scaffold(
      appBar: AppBar(
        title: const Text('WispSticker', style: TextStyle(fontWeight: FontWeight.w900, color: blue)),
        actions: [
          if (isOwner)
            IconButton(
              icon: const Icon(Icons.shield_outlined, color: purple),
              tooltip: 'Painel do dono',
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const OwnerPanel()));
                _load();
              },
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (v) async {
              if (v == 'creditos') {
                showAboutDialog(context: context, applicationName: 'WispSticker',
                    applicationVersion: WispConfig.version,
                    children: const [Text('Feito por Benny.\nPacotes com imagens reais adicionados pelo dono e personagens originais desenhados no app, sem frases nas figurinhas.\n\nFigurinhas com audio: o WhatsApp ainda nao permite audio dentro de pacote de figurinhas, entao por enquanto os pacotes vao sem som. Quando liberar, entra aqui.')]);
              } else if (v == 'sair') {
                final p = await SharedPreferences.getInstance();
                await p.remove('localEmail');
                await p.remove('isOwner');
                if (mounted) {
                  Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const Gate()));
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'creditos', child: Text('Creditos')),
              PopupMenuItem(value: 'sair', child: Text('Sair da conta')),
            ],
          ),
        ],
      ),
      floatingActionButton: Column(mainAxisSize: MainAxisSize.min, children: [
        FloatingActionButton.small(
          heroTag: 'canal',
          backgroundColor: purple,
          tooltip: 'Canal do criador',
          onPressed: () async {
            final ok = await launchUrl(Uri.parse(WispConfig.channelUrl), mode: LaunchMode.externalApplication);
            if (!ok && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Nao deu pra abrir o canal agora.')));
            }
          },
          child: const Icon(Icons.campaign, color: Colors.white, size: 18),
        ),
        const SizedBox(height: 10),
        FloatingActionButton.extended(
          heroTag: 'criar',
          backgroundColor: blue,
          onPressed: () async {
            final created = await Navigator.push<bool>(
                context, MaterialPageRoute(builder: (_) => const CreatePack()));
            if (created == true) _load();
          },
          icon: const Icon(Icons.add, color: Colors.white),
          label: const Text('Criar figurinhas', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        ),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => query = v),
            decoration: fieldDeco('Buscar Naruto, dezembro, fofas...', Icons.search),
          ),
        ),
        SizedBox(
          height: 42,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12),
              children: categories.map((c) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c),
                      selected: category == c,
                      selectedColor: purple,
                      onSelected: (_) => setState(() => category = c),
                    ),
                  )).toList()),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('${packs.length} pacotes - $total figurinhas pra voce',
                style: const TextStyle(color: Colors.white60, fontWeight: FontWeight.w700)),
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : visible.isEmpty
                  ? const Center(child: Text('Nada aqui ainda. Cria seu pacote no botao abaixo.'))
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.82),
                      itemCount: visible.length,
                      itemBuilder: (_, i) => _packCard(visible[i]),
                    ),
        ),
        Container(
          height: 52,
          alignment: Alignment.center,
          color: card,
          child: const Text('Espaco de anuncio', style: TextStyle(color: Colors.white38)),
        ),
      ]),
    );
  }

  Widget _packCard(StickerPack pack) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => PackPage(pack: pack))),
      child: Container(
        decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(20)),
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: pack.imageFiles.isNotEmpty
                ? _packImage(pack, 0)
                : StickerPreview(pack: pack, index: 0),
          )),
          const SizedBox(height: 8),
          Text(pack.name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800)),
          Text('${pack.category} - ${pack.count} figurinhas',
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ]),
      ),
    );
  }
}

/// Imagem real do pacote, inteira (sem cortar o personagem).
Widget _packImage(StickerPack pack, int index) {
  final data = pack.imageFiles[index % pack.imageFiles.length];
  return Container(
    color: const Color(0xFF101736),
    padding: const EdgeInsets.all(6),
    child: Image.file(File(data), fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => StickerPreview(pack: pack, index: index)),
  );
}

const _channel = MethodChannel('wispsticker/whatsapp');

Future<String> _filesDir() async {
  return await _channel.invokeMethod<String>('filesDir') ?? '';
}

/// Escreve as figurinhas do pacote nos arquivos internos e pede
/// pro WhatsApp adicionar, com nome WispSticker + nome do pacote.
Future<void> addPackToWhatsApp(StickerPack pack) async {
  final base = await _filesDir();
  if (base.isEmpty) throw Exception('Nao achei a pasta do app.');
  final dir = Directory('$base/stickers/${pack.id}');
  await dir.create(recursive: true);
  final files = <String>[];
  final count = pack.count.clamp(3, 30);
  for (int i = 0; i < count; i++) {
    final name = 's${i.toString().padLeft(2, '0')}';
    List<int> bytes;
    if (pack.imageFiles.isNotEmpty) {
      final src = pack.imageFiles[i % pack.imageFiles.length];
      // Imagem real nova ja esta quadrada 512 com contorno e vai como
      // esta; pacote antigo (foto da galeria) e quadrado agora.
      bytes = src.contains('/pacotes/')
          ? await File(src).readAsBytes()
          : await _photoSquarePng(src, whiteOutline: pack.whiteOutline);
    } else {
      bytes = await renderStickerPng(pack, i);
    }
    await File('${dir.path}/$name.png').writeAsBytes(bytes);
    files.add('$name.webp');
  }
  // metadata.json com todos os pacotes ja preparados
  final metaFile = File('$base/stickers/metadata.json');
  Map<String, dynamic> meta = {'packs': []};
  if (await metaFile.exists()) {
    try { meta = Map<String, dynamic>.from(jsonDecode(await metaFile.readAsString()) as Map); } catch (_) {}
  }
  final list = (meta['packs'] as List? ?? [])
      .where((e) => (e as Map)['id'] != pack.id).toList();
  list.add({
    'id': pack.id,
    'name': 'WispSticker - ${pack.name}',
    'publisher': pack.author,
    'tray': 'tray.png',
    'stickers': files,
  });
  meta['packs'] = list;
  await metaFile.writeAsString(jsonEncode(meta));
  await _channel.invokeMethod('addPack', {
    'packId': pack.id,
    'packName': 'WispSticker - ${pack.name}',
  });
}

/// Imagem escolhida vira figurinha quadrada 512x512: inteira, sem
/// cortar, com contorno branco opcional em volta do personagem.
/// Imagem com fundo transparente ganha contorno seguindo o desenho;
/// imagem retangular ganha moldura branca arredondada.
Future<List<int>> _photoSquarePng(String source, {bool whiteOutline = true}) async {
  final raw = await File(source).readAsBytes();
  final codec = await ui.instantiateImageCodec(Uint8List.fromList(raw));
  final frame = await codec.getNextFrame();
  final img = frame.image;
  const size = 512.0;
  final margin = whiteOutline ? 26.0 : 6.0;
  final double scale = math.min((size - margin * 2) / img.width, (size - margin * 2) / img.height);
  final double w = img.width * scale;
  final double h = img.height * scale;
  final dst = Rect.fromLTWH((size - w) / 2, (size - h) / 2, w, h);
  final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  if (whiteOutline) {
    // Silhueta branca deslocada em volta: vira o contorno.
    final silhouette = Paint()
      ..colorFilter = const ColorFilter.mode(Colors.white, BlendMode.srcIn);
    const r = 13.0;
    for (int i = 0; i < 16; i++) {
      final a = i * math.pi / 8;
      canvas.drawImageRect(img, src, dst.shift(Offset(r * math.cos(a), r * math.sin(a))), silhouette);
    }
    canvas.drawImageRect(img, src, dst, silhouette);
  }
  canvas.drawImageRect(img, src, dst, Paint()..filterQuality = FilterQuality.high);
  final out = await recorder.endRecording().toImage(512, 512);
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

class PackPage extends StatefulWidget {
  final StickerPack pack;
  const PackPage({super.key, required this.pack});
  @override
  State<PackPage> createState() => _PackPageState();
}

class _PackPageState extends State<PackPage> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final pack = widget.pack;
    return Scaffold(
      appBar: AppBar(title: Text(pack.name, style: const TextStyle(fontWeight: FontWeight.w800))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('${pack.category} - por ${pack.author} - ${pack.count} figurinhas',
                style: const TextStyle(color: Colors.white60)),
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 10),
            itemCount: pack.count,
            itemBuilder: (_, i) => ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: pack.imageFiles.isNotEmpty
                  ? _packImage(pack, i)
                  : StickerPreview(pack: pack, index: i),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: gradButton(
            busy ? 'Preparando...' : 'Adicionar ao WhatsApp',
            busy ? null : () async {
              setState(() => busy = true);
              try {
                await addPackToWhatsApp(pack);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Confirma no WhatsApp pra salvar o pacote.')));
                }
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Nao deu pra preparar o pacote. Tenta de novo.')));
                }
              } finally {
                if (mounted) setState(() => busy = false);
              }
            },
            icon: Icons.chat_bubble_outline,
          ),
        ),
      ]),
    );
  }
}

/// Escolher imagens do aparelho, com previa e remover tocando no X.
class ImageChooser extends StatelessWidget {
  final List<String> photos;
  final ValueChanged<List<String>> onChanged;
  const ImageChooser({super.key, required this.photos, required this.onChanged});

  Future<void> _pick() async {
    final picked = await ImagePicker().pickMultiImage();
    if (picked.isEmpty) return;
    onChanged([...photos, ...picked.map((e) => e.path)].take(30).toList());
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      gradButton('Escolher imagens (${photos.length})', _pick, icon: Icons.photo_library_outlined),
      const SizedBox(height: 6),
      const Text('Escolhe varias de uma vez. Minimo 3, maximo 30 por pacote.',
          style: TextStyle(color: Colors.white54, fontSize: 13)),
      const SizedBox(height: 12),
      if (photos.isNotEmpty)
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 10),
          itemCount: photos.length,
          itemBuilder: (_, i) => Stack(children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  color: const Color(0xFF101736),
                  padding: const EdgeInsets.all(4),
                  child: Image.file(File(photos[i]), fit: BoxFit.contain),
                ),
              ),
            ),
            Positioned(
              top: 2,
              right: 2,
              child: InkWell(
                onTap: () => onChanged([...photos]..removeAt(i)),
                child: Container(
                  decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                  padding: const EdgeInsets.all(4),
                  child: const Icon(Icons.close, size: 16, color: Colors.white),
                ),
              ),
            ),
          ]),
        ),
    ]);
  }
}

class CreatePack extends StatefulWidget {
  const CreatePack({super.key});
  @override
  State<CreatePack> createState() => _CreatePackState();
}

class _CreatePackState extends State<CreatePack> {
  final name = TextEditingController();
  List<String> photos = [];
  bool whiteOutline = true;
  bool busy = false;
  String? error;

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Coloca o nome do seu pacote.');
      return;
    }
    if (photos.length < 3) {
      setState(() => error = 'Escolhe pelo menos 3 imagens.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      await LocalPacks.create(
        key: LocalPacks.mineKey,
        owner: false,
        name: name.text.trim(),
        category: 'Meus pacotes',
        sources: photos,
        whiteOutline: whiteOutline,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Pacote salvo neste aparelho, so pra voce.')));
        Navigator.pop(context, true);
      }
    } catch (_) {
      setState(() => error = 'Nao deu pra salvar. Confere as imagens e tenta de novo.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Criar minhas figurinhas')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: fieldDeco('Nome do seu pacote', Icons.label_outline)),
        const SizedBox(height: 16),
        ImageChooser(photos: photos, onChanged: (v) => setState(() => photos = v)),
        SwitchListTile(
          title: const Text('Contorno branco de figurinha'),
          subtitle: const Text('Aquele contorno branco em volta do personagem.'),
          value: whiteOutline,
          activeColor: purple,
          onChanged: (v) => setState(() => whiteOutline = v),
        ),
        if (error != null) Text(error!, style: const TextStyle(color: Colors.orangeAccent)),
        const SizedBox(height: 12),
        gradButton(busy ? 'Salvando...' : 'Salvar pacote', busy ? null : _save, icon: Icons.save_outlined),
      ]),
    );
  }
}

/// Painel do dono: adicionar pacote com imagens reais do celular.
/// O pacote entra no catalogo deste aparelho na hora, com a imagem
/// real na capa e nas figurinhas, e a busca acha pelo nome.
class OwnerPanel extends StatefulWidget {
  const OwnerPanel({super.key});
  @override
  State<OwnerPanel> createState() => _OwnerPanelState();
}

class _OwnerPanelState extends State<OwnerPanel> {
  final name = TextEditingController();
  final category = TextEditingController(text: 'Anime');
  List<String> photos = [];
  bool whiteOutline = true;
  bool busy = false;
  String? msg;
  List<StickerPack> myOwnerPacks = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await LocalPacks.load(LocalPacks.ownerKey, owner: true);
    if (mounted) setState(() => myOwnerPacks = list);
  }

  Future<void> _add() async {
    if (name.text.trim().isEmpty) {
      setState(() => msg = 'Coloca o nome do pacote.');
      return;
    }
    if (photos.length < 3) {
      setState(() => msg = 'Escolhe pelo menos 3 imagens pro pacote.');
      return;
    }
    setState(() { busy = true; msg = null; });
    try {
      final pack = await LocalPacks.create(
        key: LocalPacks.ownerKey,
        owner: true,
        name: name.text.trim(),
        category: category.text.trim().isEmpty ? 'Anime' : category.text.trim(),
        sources: photos,
        whiteOutline: whiteOutline,
      );
      name.clear();
      setState(() {
        photos = [];
        msg = 'Pacote "${pack.name}" entrou no catalogo deste aparelho.';
      });
      await _load();
    } catch (_) {
      setState(() => msg = 'Nao deu pra salvar. Confere as imagens e tenta de novo.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Painel do dono')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Novo pacote com imagens', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('Escolhe as imagens dos personagens no seu celular. Elas viram as figurinhas do pacote, sem frase nenhuma.',
            style: TextStyle(color: Colors.white60)),
        const SizedBox(height: 14),
        TextField(controller: name, decoration: fieldDeco('Nome do pacote', Icons.label_outline)),
        const SizedBox(height: 12),
        TextField(controller: category, decoration: fieldDeco('Categoria (Anime, Meses, Fofas...)', Icons.category_outlined)),
        const SizedBox(height: 16),
        ImageChooser(photos: photos, onChanged: (v) => setState(() => photos = v)),
        SwitchListTile(
          title: const Text('Contorno branco de figurinha'),
          subtitle: const Text('Aquele contorno branco em volta do personagem.'),
          value: whiteOutline,
          activeColor: purple,
          onChanged: (v) => setState(() => whiteOutline = v),
        ),
        if (msg != null) ...[
          const SizedBox(height: 10),
          Text(msg!, style: const TextStyle(color: Colors.orangeAccent)),
        ],
        const SizedBox(height: 14),
        gradButton(busy ? 'Salvando...' : 'Adicionar pacote ao catalogo', busy ? null : _add, icon: Icons.publish),
        const SizedBox(height: 26),
        const Text('Pacotes que voce adicionou', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (myOwnerPacks.isEmpty)
          const Text('Nenhum ainda. O primeiro que voce adicionar aparece aqui e no catalogo.',
              style: TextStyle(color: Colors.white54)),
        ...myOwnerPacks.map((pack) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: SizedBox(
                width: 52,
                height: 52,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: _packImage(pack, 0),
                ),
              ),
              title: Text(pack.name),
              subtitle: Text('${pack.category} - ${pack.count} figurinhas'),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                onPressed: () async {
                  await LocalPacks.remove(LocalPacks.ownerKey, pack.id);
                  await _load();
                },
              ),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => PackPage(pack: pack))),
            )),
      ]),
    );
  }
}
