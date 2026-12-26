import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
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

/// Erro ja traduzido pra pessoa: nunca mostrar erro cru de rede.
class FriendlyException implements Exception {
  final String message;
  final int? statusCode;
  final bool connection;
  FriendlyException(this.message, {this.statusCode, this.connection = false});
  @override
  String toString() => message;
}

const offlineMsg =
    'Servidor desligado agora. Voce continua usando o app normalmente; sincroniza quando ele voltar.';

String friendlyError(Object e) {
  if (e is FriendlyException) return e.message;
  final s = e.toString();
  if (s.contains('SocketException') ||
      s.contains('ClientException') ||
      s.contains('Connection refused') ||
      s.contains('TimeoutException') ||
      s.contains('Failed host lookup')) {
    return offlineMsg;
  }
  final clean = s.replaceFirst('Exception: ', '');
  // Mensagens nossas, curtas e em portugues, podem aparecer.
  if (!clean.contains('://') && !clean.contains('127.0.0.1') && clean.length < 140) {
    return clean;
  }
  return 'Nao deu agora. Tenta de novo daqui a pouco.';
}

class Api {
  static Future<String> server() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('server') ?? WispConfig.defaultServer;
  }

  static Future<Map<String, dynamic>> call(String method, String path,
      [Map<String, dynamic>? data, int timeoutSeconds = 8]) async {
    final p = await SharedPreferences.getInstance();
    final token = p.getString('token') ?? '';
    final uri = Uri.parse('${await server()}$path');
    final headers = {'Content-Type': 'application/json', if (token.isNotEmpty) 'Authorization': 'Bearer $token'};
    http.Response r;
    try {
      r = method == 'GET'
          ? await http.get(uri, headers: headers).timeout(Duration(seconds: timeoutSeconds))
          : method == 'DELETE'
              ? await http.delete(uri, headers: headers).timeout(Duration(seconds: timeoutSeconds))
              : await http.post(uri, headers: headers, body: jsonEncode(data ?? {}))
                  .timeout(Duration(seconds: timeoutSeconds));
    } catch (e) {
      throw FriendlyException(offlineMsg, connection: true);
    }
    dynamic decoded;
    try {
      decoded = jsonDecode(r.body.isEmpty ? '{}' : r.body);
    } catch (_) {
      throw FriendlyException('O servidor respondeu estranho. Tenta de novo daqui a pouco.',
          statusCode: r.statusCode);
    }
    if (r.statusCode >= 400) {
      throw FriendlyException(
          decoded is Map ? (decoded['error'] ?? 'Nao deu agora.').toString() : 'Nao deu agora.',
          statusCode: r.statusCode);
    }
    return Map<String, dynamic>.from(decoded as Map);
  }
}

/// Conta local no aparelho: e-mail + senha so em hash com sal.
/// O app inteiro funciona com ela, mesmo sem servidor.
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
    final rnd = Random.secure();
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
    await p.setString('email', email);
    await p.setBool('isOwner', email == WispConfig.ownerEmail);
  }

  static Future<String> currentEmail() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('localEmail') ?? p.getString('email') ?? '';
  }

  /// Com o servidor ligado, cria/entra na conta de la e guarda o token.
  /// Sem servidor, nao faz nada: a conta local ja vale.
  static Future<bool> syncWithServer(String email, String password, {required bool register}) async {
    try {
      Map<String, dynamic> r;
      if (register && email != WispConfig.ownerEmail) {
        try {
          r = await Api.call('POST', '/api/register', {'email': email, 'password': password}, 5);
        } on FriendlyException catch (e) {
          if (e.statusCode != 409) rethrow;
          r = await Api.call('POST', '/api/login', {'email': email, 'password': password}, 5);
        }
      } else {
        try {
          r = await Api.call('POST', '/api/login', {'email': email, 'password': password}, 5);
        } on FriendlyException catch (e) {
          // Conta local nova que o servidor ainda nao conhece: cria la.
          if (e.statusCode != 401 || email == WispConfig.ownerEmail) rethrow;
          r = await Api.call('POST', '/api/register', {'email': email, 'password': password}, 5);
        }
      }
      final p = await SharedPreferences.getInstance();
      await p.setString('token', r['token'].toString());
      await p.setBool('isOwner', r['isOwner'] == true);
      await p.setBool('syncPending', false);
      return true;
    } catch (_) {
      final p = await SharedPreferences.getInstance();
      await p.setBool('syncPending', true);
      return false;
    }
  }
}

/// Fila do que foi feito offline (curtida, download, pacote publicado)
/// pra sincronizar quando o servidor voltar.
class SyncQueue {
  static Future<List<Map<String, dynamic>>> _load(SharedPreferences p) async {
    try {
      return (jsonDecode(p.getString('pendingActions') ?? '[]') as List)
          .map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(SharedPreferences p, List<Map<String, dynamic>> list) =>
      p.setString('pendingActions', jsonEncode(list));

  static Future<void> add(Map<String, dynamic> action) async {
    final p = await SharedPreferences.getInstance();
    action['email'] = await LocalAccount.currentEmail();
    var list = await _load(p);
    if (action['type'] == 'like') {
      list = list.where((a) => !(a['type'] == 'like' && a['id'] == action['id'] && a['email'] == action['email'])).toList();
    }
    list.add(action);
    await _save(p, list);
  }

  static Future<List<Map<String, dynamic>>> pending() async {
    final p = await SharedPreferences.getInstance();
    return _load(p);
  }

  /// Manda a fila pro servidor. Sem token ou sem servidor, guarda pra depois.
  static Future<bool> flush() async {
    final p = await SharedPreferences.getInstance();
    if ((p.getString('token') ?? '').isEmpty) return false;
    final email = await LocalAccount.currentEmail();
    final list = await _load(p);
    final rest = <Map<String, dynamic>>[];
    var ok = true;
    for (final a in list) {
      if (a['email'] != email) { rest.add(a); continue; }
      try {
        switch (a['type']) {
          case 'like':
            await Api.call('POST', '/api/packs/${a['id']}/like', {'liked': a['liked'] == true}, 6);
            break;
          case 'download':
            await Api.call('POST', '/api/packs/${a['id']}/download', {}, 6);
            break;
          case 'publish':
            final images = <String>[];
            for (final f in (a['files'] as List? ?? [])) {
              final png = await _photoSquarePng(f.toString());
              images.add('data:image/png;base64,${base64Encode(png)}');
            }
            await Api.call('POST', '/api/packs',
                {'name': a['name'], 'category': 'Da galera', 'images': images}, 30);
            break;
          case 'ownerPack':
            await Api.call('POST', '/api/packs', {
              'name': a['name'], 'category': a['category'], 'motif': a['motif'],
              'colors': a['colors'], 'phrases': a['phrases'],
            }, 15);
            break;
        }
      } catch (_) {
        ok = false;
        rest.add(a);
      }
    }
    await _save(p, rest);
    return ok && rest.where((a) => a['email'] == email).isEmpty;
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
      logged = (p.getString('localEmail') ?? '').isNotEmpty || (p.getString('token') ?? '').isNotEmpty;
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
        await LocalAccount.startSession(mail);
        // Servidor ligado: sincroniza a conta. Desligado: entra do mesmo jeito.
        await LocalAccount.syncWithServer(mail, password, register: true);
        widget.onDone();
      } else if (await LocalAccount.exists(mail)) {
        if (!await LocalAccount.check(mail, password)) {
          setState(() => error = 'E-mail ou senha errados.');
          return;
        }
        await LocalAccount.startSession(mail);
        await LocalAccount.syncWithServer(mail, password, register: false);
        widget.onDone();
      } else {
        // Conta que so existe no servidor (aparelho novo): tenta la.
        // Sem servidor, orienta a criar a conta local.
        try {
          final r = await Api.call('POST', '/api/login', {'email': mail, 'password': password}, 5);
          await LocalAccount.create(mail, password);
          await LocalAccount.startSession(mail);
          final p = await SharedPreferences.getInstance();
          await p.setString('token', r['token'].toString());
          await p.setBool('isOwner', r['isOwner'] == true);
          widget.onDone();
        } on FriendlyException catch (e) {
          setState(() => error = e.connection
              ? 'Conta nao achada neste aparelho. Cria uma conta pra entrar sem servidor.'
              : 'E-mail ou senha errados.');
        }
      }
    } catch (e) {
      setState(() => error = friendlyError(e));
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
          const Text('Funciona sem servidor: sua conta fica guardada neste aparelho.',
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
  String? notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final mail = await LocalAccount.currentEmail();
    isOwner = (p.getBool('isOwner') ?? false) || mail == WispConfig.ownerEmail;
    mine = _loadMine(p);
    // Catalogo completo aparece na hora, sem esperar servidor.
    _applyLocalStats(p, mail);
    packs = List.of(builtinPacks);
    if (mounted) setState(() => loading = false);
    await _sync(p, mail);
  }

  void _applyLocalStats(SharedPreferences p, String mail) {
    Map<String, dynamic> known = {};
    try {
      known = Map<String, dynamic>.from(jsonDecode(p.getString('knownStats') ?? '{}') as Map);
    } catch (_) {}
    final liked = (p.getStringList('localLikes:$mail') ?? []).toSet();
    for (final pack in builtinPacks) {
      final st = known[pack.id];
      pack.likes = st is Map ? (st['likes'] as num?)?.toInt() ?? 0 : 0;
      pack.downloads = st is Map ? (st['downloads'] as num?)?.toInt() ?? 0 : 0;
      pack.liked = liked.contains(pack.id);
      if (pack.liked && pack.likes < 1) pack.likes = 1;
    }
  }

  Future<void> _saveKnownStats(SharedPreferences p) async {
    final known = <String, dynamic>{};
    for (final pack in packs) {
      known[pack.id] = {'likes': pack.likes, 'downloads': pack.downloads, 'liked': pack.liked};
    }
    await p.setString('knownStats', jsonEncode(known));
  }

  /// Servidor ligado: manda a fila offline e busca pacotes/curtidas de la.
  /// Desligado: fica tudo como esta, com aviso amigavel.
  Future<void> _sync(SharedPreferences p, String mail) async {
    try {
      await SyncQueue.flush();
      final r = await Api.call('GET', '/api/packs', null, 6);
      final stats = Map<String, dynamic>.from(r['stats'] as Map? ?? {});
      final likedLocal = (p.getStringList('localLikes:$mail') ?? []).toSet();
      final pending = await SyncQueue.pending();
      int pendingDownloads(String id) =>
          pending.where((a) => a['type'] == 'download' && a['id'] == id && a['email'] == mail).length;
      bool pendingLike(String id) =>
          pending.any((a) => a['type'] == 'like' && a['id'] == id && a['email'] == mail);
      void merge(StickerPack pack, Map? st) {
        if (st != null) {
          pack.likes = (st['likes'] as num?)?.toInt() ?? 0;
          pack.downloads = (st['downloads'] as num?)?.toInt() ?? 0;
          pack.liked = st['liked'] == true;
        }
        // O que ainda nao sincronizou continua valendo na tela.
        if (pendingLike(pack.id) && likedLocal.contains(pack.id) && !pack.liked) {
          pack.liked = true;
          pack.likes++;
        }
        pack.downloads += pendingDownloads(pack.id);
      }
      for (final pack in builtinPacks) {
        final st = stats[pack.id];
        merge(pack, st is Map ? st : null);
      }
      final remote = (r['packs'] as List? ?? []).map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        final pack = StickerPack(
          id: m['id'] as String,
          name: m['name'] as String,
          category: (m['category'] ?? 'Da galera') as String,
          motif: (m['motif'] ?? 'star') as String,
          colors: ((m['colors'] as List?) ?? [0xFF7C3AED, 0xFF06B6D4])
              .map((c) => Color((c as num).toInt())).toList(),
          phrases: ((m['phrases'] as List?) ?? []).map((e) => e.toString()).toList(),
          author: (m['author'] ?? 'Galera') as String,
          builtin: false,
          imageFiles: ((m['images'] as List?) ?? []).map((e) => e.toString()).toList(),
          likes: (m['likes'] as num?)?.toInt() ?? 0,
          downloads: (m['downloads'] as num?)?.toInt() ?? 0,
          liked: m['liked'] == true,
        );
        merge(pack, {'likes': pack.likes, 'downloads': pack.downloads, 'liked': pack.liked});
        return pack;
      }).toList();
      packs = [...remote, ...builtinPacks];
      notice = null;
      await _saveKnownStats(p);
    } catch (e) {
      packs = List.of(builtinPacks);
      notice = 'Modo offline: os pacotes do app estao todos aqui. Curtidas e pacotes da galera sincronizam quando o servidor ligar.';
    }
    if (mounted) setState(() {});
  }

  List<StickerPack> _loadMine(SharedPreferences p) {
    try {
      final raw = p.getString('myPacks') ?? '[]';
      return (jsonDecode(raw) as List).map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return StickerPack(
          id: m['id'] as String, name: m['name'] as String,
          category: 'Meus pacotes', motif: 'star',
          colors: const [blue, purple], phrases: const [],
          author: 'Voce', builtin: false,
          imageFiles: ((m['files'] as List?) ?? []).map((x) => x.toString()).toList(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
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
      list = [...mine, ...packs]
          .where((p) =>
              _norm(p.name).contains(q) ||
              _norm(p.category).contains(q) ||
              _norm(p.id).contains(q) ||
              p.phrases.any((f) => _norm(f).contains(q)))
          .toList();
    }
    return list;
  }

  Future<void> _like(StickerPack pack) async {
    setState(() {
      pack.liked = !pack.liked;
      pack.likes += pack.liked ? 1 : -1;
      if (pack.likes < 0) pack.likes = 0;
    });
    // Curtida vale na hora e fica guardada no aparelho.
    final p = await SharedPreferences.getInstance();
    final mail = await LocalAccount.currentEmail();
    final liked = (p.getStringList('localLikes:$mail') ?? []).toSet();
    if (pack.liked) { liked.add(pack.id); } else { liked.remove(pack.id); }
    await p.setStringList('localLikes:$mail', liked.toList());
    await _saveKnownStats(p);
    await SyncQueue.add({'type': 'like', 'id': pack.id, 'liked': pack.liked});
    final synced = await SyncQueue.flush();
    if (!synced && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Curtida guardada aqui; sincroniza quando o servidor voltar.')));
    }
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
                    children: const [Text('Feito por Benny.\nFigurinhas originais desenhadas no app.\n\nFigurinhas com audio: o WhatsApp ainda nao permite audio dentro de pacote de figurinhas, entao por enquanto os pacotes vao sem som. Quando liberar, entra aqui.')]);
              } else if (v == 'servidor') {
                await _serverDialog();
              } else if (v == 'sair') {
                final p = await SharedPreferences.getInstance();
                await p.remove('token');
                await p.remove('localEmail');
                await p.remove('isOwner');
                if (mounted) {
                  Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const Gate()));
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'creditos', child: Text('Creditos')),
              PopupMenuItem(value: 'servidor', child: Text('Endereco do servidor')),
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
        if (notice != null)
          Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Text(notice!, style: const TextStyle(color: Colors.orangeAccent, fontSize: 13))),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : visible.isEmpty
                  ? const Center(child: Text('Nada aqui ainda. Cria seu pacote no botao abaixo.'))
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.78),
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
          MaterialPageRoute(builder: (_) => PackPage(pack: pack, onLike: () => _like(pack)))),
      child: Container(
        decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(20)),
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: pack.imageFiles.isNotEmpty && pack.phrases.isEmpty
                ? _packImage(pack, 0)
                : StickerPreview(pack: pack, index: 0),
          )),
          const SizedBox(height: 8),
          Text(pack.name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800)),
          Text('${pack.category} - ${pack.count} figurinhas',
              style: const TextStyle(color: Colors.white54, fontSize: 12)),
          Row(children: [
            InkWell(
              onTap: () => _like(pack),
              child: Row(children: [
                Icon(pack.liked ? Icons.favorite : Icons.favorite_border,
                    size: 18, color: pack.liked ? Colors.pinkAccent : Colors.white60),
                const SizedBox(width: 4),
                Text('${pack.likes}', style: const TextStyle(fontSize: 12)),
              ]),
            ),
            const SizedBox(width: 14),
            const Icon(Icons.download_outlined, size: 18, color: Colors.white60),
            const SizedBox(width: 4),
            Text('${pack.downloads}', style: const TextStyle(fontSize: 12)),
          ]),
        ]),
      ),
    );
  }

  Future<void> _serverDialog() async {
    final ctrl = TextEditingController(text: await Api.server());
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Endereco do servidor'),
        content: TextField(controller: ctrl, decoration: fieldDeco('http://IP:8791', Icons.dns_outlined)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          TextButton(
            onPressed: () async {
              var v = ctrl.text.trim();
              if (!v.startsWith('http')) v = 'http://$v';
              if (v.endsWith('/')) v = v.substring(0, v.length - 1);
              final p = await SharedPreferences.getInstance();
              await p.setString('server', v);
              if (mounted) Navigator.pop(context);
              _load();
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }
}

Widget _packImage(StickerPack pack, int index) {
  final data = pack.imageFiles[index % pack.imageFiles.length];
  if (data.startsWith('data:') || data.length > 200) {
    try {
      return Image.memory(base64Decode(data.split(',').last), fit: BoxFit.cover);
    } catch (_) {}
  }
  return Image.file(File(data), fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => StickerPreview(pack: pack, index: index));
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
    if (pack.imageFiles.isNotEmpty && pack.phrases.isEmpty) {
      bytes = await _photoSquarePng(pack.imageFiles[i % pack.imageFiles.length]);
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
  await SyncQueue.add({'type': 'download', 'id': pack.id});
  await SyncQueue.flush();
}

/// Foto da pessoa vira figurinha quadrada 512x512.
Future<List<int>> _photoSquarePng(String source) async {
  List<int> raw;
  if (source.startsWith('data:') || source.length > 200) {
    raw = base64Decode(source.split(',').last);
  } else {
    raw = await File(source).readAsBytes();
  }
  final codec = await ui.instantiateImageCodec(Uint8List.fromList(raw));
  final frame = await codec.getNextFrame();
  final img = frame.image;
  final side = img.width < img.height ? img.width : img.height;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImageRect(
    img,
    Rect.fromLTWH((img.width - side) / 2, (img.height - side) / 2, side.toDouble(), side.toDouble()),
    const Rect.fromLTWH(0, 0, 512, 512),
    Paint(),
  );
  final out = await recorder.endRecording().toImage(512, 512);
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

class PackPage extends StatefulWidget {
  final StickerPack pack;
  final VoidCallback onLike;
  const PackPage({super.key, required this.pack, required this.onLike});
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
          child: Row(children: [
            Expanded(child: Text('${pack.category} - por ${pack.author} - ${pack.count} figurinhas',
                style: const TextStyle(color: Colors.white60))),
            InkWell(
              onTap: () { widget.onLike(); setState(() {}); },
              child: Row(children: [
                Icon(pack.liked ? Icons.favorite : Icons.favorite_border,
                    color: pack.liked ? Colors.pinkAccent : Colors.white60),
                const SizedBox(width: 4),
                Text('${pack.likes}'),
              ]),
            ),
            const SizedBox(width: 14),
            const Icon(Icons.download_outlined, color: Colors.white60),
            const SizedBox(width: 4),
            Text('${pack.downloads}'),
          ]),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 10),
            itemCount: pack.count,
            itemBuilder: (_, i) => ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: pack.imageFiles.isNotEmpty && pack.phrases.isEmpty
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
                  setState(() => pack.downloads++);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Confirma no WhatsApp pra salvar o pacote.')));
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(friendlyError(e))));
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

class CreatePack extends StatefulWidget {
  const CreatePack({super.key});
  @override
  State<CreatePack> createState() => _CreatePackState();
}

class _CreatePackState extends State<CreatePack> {
  final name = TextEditingController();
  List<String> photos = [];
  bool publish = false;
  bool busy = false;
  String? error;

  Future<void> _pick() async {
    final picked = await ImagePicker().pickMultiImage(imageQuality: 85);
    if (picked.isEmpty) return;
    setState(() => photos = [...photos, ...picked.map((e) => e.path)].take(30).toList());
  }

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Coloca o nome do seu pacote.');
      return;
    }
    if (photos.length < 3) {
      setState(() => error = 'Escolhe pelo menos 3 fotos.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      final p = await SharedPreferences.getInstance();
      final id = 'meu-${DateTime.now().millisecondsSinceEpoch}';
      final raw = p.getString('myPacks') ?? '[]';
      final list = jsonDecode(raw) as List;
      list.add({'id': id, 'name': name.text.trim(), 'files': photos});
      await p.setString('myPacks', jsonEncode(list));
      var msg = 'Pacote salvo so pra voce.';
      if (publish) {
        await SyncQueue.add({'type': 'publish', 'name': name.text.trim(), 'files': photos});
        final synced = await SyncQueue.flush();
        msg = synced
            ? 'Pacote publicado pra todo mundo.'
            : 'Pacote salvo aqui. Ele publica pra todo mundo quando o servidor ligar.';
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        Navigator.pop(context, true);
      }
    } catch (e) {
      setState(() => error = friendlyError(e));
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
        gradButton('Escolher fotos (${photos.length})', _pick, icon: Icons.photo_library_outlined),
        const SizedBox(height: 12),
        if (photos.isNotEmpty)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 10),
            itemCount: photos.length,
            itemBuilder: (_, i) => ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.file(File(photos[i]), fit: BoxFit.cover),
            ),
          ),
        SwitchListTile(
          title: const Text('Publicar pra todo mundo'),
          subtitle: const Text('Desligado: fica privado, so pra voce.'),
          value: publish,
          activeColor: purple,
          onChanged: (v) => setState(() => publish = v),
        ),
        if (error != null) Text(error!, style: const TextStyle(color: Colors.orangeAccent)),
        const SizedBox(height: 12),
        gradButton(busy ? 'Salvando...' : 'Salvar pacote', busy ? null : _save, icon: Icons.save_outlined),
      ]),
    );
  }
}

class OwnerPanel extends StatefulWidget {
  const OwnerPanel({super.key});
  @override
  State<OwnerPanel> createState() => _OwnerPanelState();
}

class _OwnerPanelState extends State<OwnerPanel> {
  final name = TextEditingController();
  final category = TextEditingController(text: 'Anime');
  final phrases = TextEditingController();
  String motif = 'star';
  int colorIdx = 0;
  bool busy = false;
  String? msg;
  List<dynamic> published = [];
  int users = 0;

  static const colorPairs = [
    [0xFF7C3AED, 0xFF06B6D4],
    [0xFFEC4899, 0xFFA855F7],
    [0xFFF97316, 0xFFDC2626],
    [0xFF16A34A, 0xFF0EA5E9],
    [0xFF111827, 0xFF7C3AED],
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.call('GET', '/api/owner/overview');
      setState(() {
        users = (r['users'] as num?)?.toInt() ?? 0;
        published = r['packs'] as List? ?? [];
      });
    } catch (e) {
      setState(() => msg = friendlyError(e));
    }
  }

  Future<void> _add() async {
    final lines = phrases.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (name.text.trim().isEmpty || lines.length < 3) {
      setState(() => msg = 'Nome do pacote e pelo menos 3 frases, uma por linha.');
      return;
    }
    setState(() { busy = true; msg = null; });
    try {
      await SyncQueue.add({
        'type': 'ownerPack', 'name': name.text.trim(),
        'category': category.text.trim().isEmpty ? 'Anime' : category.text.trim(),
        'motif': motif, 'colors': colorPairs[colorIdx], 'phrases': lines,
      });
      final synced = await SyncQueue.flush();
      name.clear();
      phrases.clear();
      setState(() => msg = synced
          ? 'Pacote entrou no catalogo pra todo mundo.'
          : 'Pacote guardado aqui. Ele entra pra todo mundo quando o servidor ligar.');
      if (synced) _load();
    } catch (e) {
      setState(() => msg = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Painel do dono')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Contas no app: $users - Pacotes publicados: ${published.length}',
            style: const TextStyle(color: Colors.white60, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        const Text('Novo pacote', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        TextField(controller: name, decoration: fieldDeco('Nome do pacote', Icons.label_outline)),
        const SizedBox(height: 12),
        TextField(controller: category, decoration: fieldDeco('Categoria (Anime, Meses, Fofas...)', Icons.category_outlined)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: motif,
          decoration: fieldDeco('Simbolo da figurinha', Icons.auto_awesome_outlined),
          items: const ['star', 'heart', 'spiral', 'wings', 'hat', 'mask', 'bolt', 'moon', 'fire', 'wave', 'crown', 'leaf', 'sword', 'smile', 'cat', 'paw']
              .map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
          onChanged: (v) => setState(() => motif = v ?? 'star'),
        ),
        const SizedBox(height: 12),
        Row(children: [
          const Text('Cores: '),
          ...List.generate(colorPairs.length, (i) => InkWell(
                onTap: () => setState(() => colorIdx = i),
                child: Container(
                  width: 34, height: 34, margin: const EdgeInsets.only(left: 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: colorPairs[i].map((c) => Color(c)).toList()),
                    shape: BoxShape.circle,
                    border: Border.all(color: colorIdx == i ? Colors.white : Colors.transparent, width: 3),
                  ),
                ),
              )),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: phrases,
          maxLines: 8,
          decoration: fieldDeco('Frases das figurinhas, uma por linha', Icons.format_quote_outlined),
        ),
        if (msg != null) ...[
          const SizedBox(height: 10),
          Text(msg!, style: const TextStyle(color: Colors.orangeAccent)),
        ],
        const SizedBox(height: 14),
        gradButton(busy ? 'Publicando...' : 'Adicionar pacote pra todo mundo', busy ? null : _add, icon: Icons.publish),
        const SizedBox(height: 24),
        const Text('Pacotes publicados', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        ...published.map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          return ListTile(
            title: Text(m['name'] as String),
            subtitle: Text('${m['category']} - curtidas ${m['likes']} - downloads ${m['downloads']}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              onPressed: () async {
                try {
                  await Api.call('DELETE', '/api/owner/packs/${m['id']}');
                  _load();
                } catch (e) {
                  setState(() => msg = friendlyError(e));
                }
              },
            ),
          );
        }),
      ]),
    );
  }
}
