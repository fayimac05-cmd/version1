// lib/admin/finance_shell.dart
// Espace FINANCE séparé : c'est ce que voient le Responsable Finance, le Caissier
// et le Comptable à leur connexion. Le menu ne montre que ce que leur rôle permet
// (le serveur refuse de toute façon ce qui n'est pas autorisé).
import 'package:flutter/material.dart';
import '../config/etablissement_config.dart';
import '../models/admin_role.dart';
import '../models/student_profile.dart';
import '../pages/finance_ui.dart';
import '../pages/splash_screen.dart';
import '../services/finance_service.dart';
import '../widgets/change_password_sheet.dart';
import '../widgets/scolarhub_logo.dart';
import 'admin_finances.dart';
import 'admin_finances_caisse.dart';
import 'admin_finances_etudiants.dart';
import 'admin_finances_grille.dart';

class _Entree {
  final String cle;
  final String label;
  final IconData icone;
  final String groupe;
  final String action; // droit nécessaire (voir FinDroits.peut)
  const _Entree(this.cle, this.label, this.icone, this.groupe, this.action);
}

const List<_Entree> _toutesLesEntrees = [
  _Entree('vue', "Vue d'ensemble", Icons.dashboard_rounded, 'PILOTAGE', 'rapport'),
  _Entree('etudiants', 'Étudiants & comptes', Icons.groups_rounded, 'ÉTUDIANTS', 'etudiants'),
  _Entree('caisse', 'Caisse', Icons.point_of_sale_rounded, 'CAISSE', 'caisse'),
  _Entree('journal', 'Journal', Icons.menu_book_rounded, 'CAISSE', 'journal'),
  _Entree('grille', 'Grille tarifaire', Icons.price_change_rounded, 'CONFIGURATION', 'grille'),
  _Entree('depenses', 'Dépenses', Icons.outbox_rounded, 'COMPTABILITÉ', 'depenses'),
];

class FinanceShell extends StatefulWidget {
  final StudentProfile profile;
  final VoidCallback onLogout;
  final AdminRole role;
  const FinanceShell({super.key, required this.profile, required this.onLogout, required this.role});

  @override
  State<FinanceShell> createState() => _FinanceShellState();
}

class _FinanceShellState extends State<FinanceShell> {
  static const Color _navy = Color(0xFF0B1E4D);
  static const Color _navyMuted = Color(0xFF9DB4D5);
  static const Color _navyFaint = Color(0xFF7895BD);

  final GlobalKey<ScaffoldState> _cle = GlobalKey<ScaffoldState>();
  bool _pret = false;
  String? _erreur;
  List<_Entree> _menu = [];
  int _idx = 0;
  String? _annee;
  List<String> _annees = [];

  @override
  void initState() {
    super.initState();
    _initialiser();
  }

  Future<void> _initialiser() async {
    setState(() {
      _pret = false;
      _erreur = null;
    });
    final d = await FinanceService.droits();
    if (!mounted) return;
    if (d['success'] != true) {
      setState(() => _erreur = '${d['message'] ?? 'Impossible de charger vos droits.'}');
      return;
    }
    FinDroits.admin = d['admin'] == true;
    FinDroits.caisse = d['caisse'] == true;
    FinDroits.role = '${d['role'] ?? ''}';
    FinDroits.caps = ((d['capacites'] as List?) ?? const []).map((e) => '$e').toSet();
    _menu = [for (final e in _toutesLesEntrees) if (FinDroits.peut(e.action)) e];
    if (FinDroits.peut('grille') || FinDroits.peut('grille_lecture')) {
      await _chargerAnnees();
    }
    if (!mounted) return;
    setState(() => _pret = true);
  }

  Future<void> _chargerAnnees() async {
    final r = await FinanceService.grilles(_annee);
    if (!mounted) return;
    if (r['success'] == true) {
      _annee = '${r['annee']}';
      _annees = ((r['annees'] as List?) ?? const []).map((e) => '$e').toList();
      if (!_annees.contains(_annee)) _annees.insert(0, _annee!);
    }
    if (_pret) setState(() {});
  }

  void _aller(int i) {
    if (i == _idx) return;
    setState(() => _idx = i);
    if (_cle.currentState?.isDrawerOpen == true) Navigator.pop(context);
  }

  Future<void> _deconnexion() async {
    final oui = await finConfirmer(context, 'Déconnexion', 'Voulez-vous vraiment vous déconnecter ?', oui: 'Se déconnecter', danger: true);
    if (!oui || !mounted) return;
    widget.onLogout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const SplashScreen()), (_) => false);
  }

  String get _initiales {
    final p = widget.profile.prenoms;
    final n = widget.profile.nom;
    return '${p.isNotEmpty ? p[0].toUpperCase() : '?'}${n.isNotEmpty ? n[0].toUpperCase() : ''}';
  }

  String get _nomComplet => '${widget.profile.prenoms} ${widget.profile.nom}'.trim();

  Widget _page(String cle) {
    switch (cle) {
      case 'vue':
        return FinTabRapport(key: ValueKey('rap$_annee'), annee: _annee);
      case 'etudiants':
        return AdminFinancesEtudiants(key: ValueKey('etu$_annee'), annee: _annee);
      case 'caisse':
        return const AdminFinancesCaisse();
      case 'journal':
        return const AdminFinancesJournal();
      case 'grille':
        return AdminFinancesGrille(
          key: ValueKey('gri$_annee'),
          annee: _annee,
          onChangeAnnee: (a) async {
            _annee = a;
            await _chargerAnnees();
          },
        );
      case 'depenses':
        return FinTabDepenses(key: ValueKey('dep$_annee'), annee: _annee);
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.of(context).size.width < 900;
    if (_erreur != null) {
      return Scaffold(
        backgroundColor: finFond,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.error_outline_rounded, size: 46, color: finRouge),
              const SizedBox(height: 10),
              Text(_erreur!, textAlign: TextAlign.center, style: const TextStyle(color: finRouge)),
              const SizedBox(height: 14),
              FilledButton(onPressed: _initialiser, child: const Text('Réessayer')),
              TextButton(onPressed: _deconnexion, child: const Text('Se déconnecter')),
            ]),
          ),
        ),
      );
    }
    if (!_pret) {
      return const Scaffold(backgroundColor: finFond, body: Center(child: CircularProgressIndicator()));
    }
    if (_menu.isEmpty) {
      return Scaffold(
        backgroundColor: finFond,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.lock_outline_rounded, size: 46, color: finGris),
              const SizedBox(height: 10),
              const Text("Aucun écran n'est ouvert pour votre rôle. Contactez le Super Admin.", textAlign: TextAlign.center),
              const SizedBox(height: 14),
              TextButton(onPressed: _deconnexion, child: const Text('Se déconnecter')),
            ]),
          ),
        ),
      );
    }
    if (_idx >= _menu.length) _idx = 0;
    final courant = _menu[_idx];

    return Scaffold(
      key: _cle,
      backgroundColor: finFond,
      drawer: mobile ? Drawer(backgroundColor: _navy, child: _sidebar()) : null,
      body: Row(children: [
        if (!mobile) SizedBox(width: 262, child: _sidebar()),
        Expanded(
          child: Column(children: [
            _topbar(courant, mobile),
            Expanded(child: KeyedSubtree(key: ValueKey('${courant.cle}'), child: _page(courant.cle))),
          ]),
        ),
      ]),
    );
  }

  // ── Barre du haut ───────────────────────────────────────────
  Widget _topbar(_Entree e, bool mobile) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.5))),
      child: Row(children: [
        if (mobile) IconButton(icon: const Icon(Icons.menu_rounded, color: finTexte), onPressed: () => _cle.currentState?.openDrawer()),
        const SizedBox(width: 4),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: finTexte)),
            Text('Finance · ${widget.role.label}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: finGris)),
          ]),
        ),
        if (_annees.isNotEmpty)
          PopupMenuButton<String>(
            tooltip: 'Année académique',
            onSelected: (a) => setState(() => _annee = a),
            itemBuilder: (_) => [for (final a in _annees) PopupMenuItem(value: a, child: Text(a))],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: finFond, borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.calendar_month_rounded, size: 16, color: finBleu),
                const SizedBox(width: 6),
                Text(_annee ?? '', style: const TextStyle(fontWeight: FontWeight.w700, color: finBleu)),
                const Icon(Icons.arrow_drop_down_rounded, color: finBleu),
              ]),
            ),
          ),
        const SizedBox(width: 8),
        PopupMenuButton<String>(
          tooltip: 'Mon compte',
          onSelected: (v) {
            if (v == 'mdp') showChangePasswordSheet(context);
            if (v == 'out') _deconnexion();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'mdp', child: Text('Changer mon mot de passe')),
            PopupMenuItem(value: 'out', child: Text('Déconnexion', style: TextStyle(color: finRouge))),
          ],
          child: CircleAvatar(
            radius: 18,
            backgroundColor: finBleu,
            child: Text(_initiales, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
          ),
        ),
      ]),
    );
  }

  // ── Menu latéral ────────────────────────────────────────────
  Widget _sidebar() {
    final groupes = <String>[];
    for (final e in _menu) {
      if (!groupes.contains(e.groupe)) groupes.add(e.groupe);
    }
    return Container(
      color: _navy,
      child: Column(children: [
        Container(
          height: 70,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            const ScolarHubLogo(size: 36, surFondSombre: true),
            const SizedBox(width: 10),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const ScolarHubTitle(height: 17, surFondSombre: true),
                Text(
                  EtablissementConfig.instance.nom.isNotEmpty ? EtablissementConfig.instance.nom : 'IST Ouaga 2000',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: _navyMuted),
                ),
              ]),
            ),
          ]),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              child: Text(_initiales, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_nomComplet, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 3),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: finJaune.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
                  child: Text(widget.role.label.toUpperCase(), style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: finJaune, letterSpacing: 0.5)),
                ),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), children: [
            for (final g in groupes) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 5),
                child: Text(g, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _navyFaint, letterSpacing: 1.0)),
              ),
              for (var i = 0; i < _menu.length; i++)
                if (_menu[i].groupe == g) _ligneMenu(i),
            ],
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _deconnexion,
              icon: const Icon(Icons.logout_rounded, size: 18, color: Colors.redAccent),
              label: const Text('Déconnexion', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700)),
              style: OutlinedButton.styleFrom(side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.5)), padding: const EdgeInsets.symmetric(vertical: 12)),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _ligneMenu(int i) {
    final e = _menu[i];
    final actif = i == _idx;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: actif ? Colors.white.withValues(alpha: 0.14) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _aller(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(children: [
              Icon(e.icone, size: 20, color: actif ? finJaune : _navyMuted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(e.label, style: TextStyle(fontSize: 13.5, fontWeight: actif ? FontWeight.w800 : FontWeight.w600, color: actif ? Colors.white : _navyMuted)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
