// lib/admin/finance_shell.dart
// Espace FINANCE séparé (Responsable Finance, Caissier, Comptable), dans le style des maquettes :
// menu bleu avec l'entrée active en jaune, barre du haut (recherche, cloche, année), pages à cartes.
// Le menu ne montre que ce que le rôle permet (le serveur refuse de toute façon le reste).
import 'package:flutter/material.dart';
import '../config/etablissement_config.dart';
import '../models/admin_role.dart';
import '../models/student_profile.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../pages/splash_screen.dart';
import '../services/finance_service.dart';
import '../widgets/change_password_sheet.dart';
import '../widgets/scolarhub_logo.dart';
import 'admin_finances.dart';
import 'admin_finances_caisse.dart';
import 'admin_finances_etudiants.dart';
import 'admin_finances_grille.dart';
import 'finance_inscriptions_page.dart';
import 'finance_impayes_page.dart';
import 'finance_vue_page.dart';
import 'finance_caisse_page.dart';
import 'finance_encaissements_page.dart';
import 'finance_depenses_page.dart';
import 'finance_recus_page.dart';
import 'finance_parametres_page.dart';
import 'finance_personnel_page.dart';

class _Entree {
  final String cle;
  final String label;
  final IconData icone;
  final List<String> actions; // l'une de ces capacités suffit (voir FinDroits.peut)
  const _Entree(this.cle, this.label, this.icone, this.actions);
}

// Ordre du menu = celui des maquettes. Les pages pas encore refaites (Impayés & relances,
// Personnel & Salaires, Reçus & Rapports, Paramètres financiers) s'ajouteront ici.
const List<_Entree> _toutesLesEntrees = [
  _Entree('vue', "Vue d'ensemble", Icons.home_rounded, ['rapport']),
  _Entree('grille', 'Grille tarifaire', Icons.layers_rounded, ['grille', 'grille_lecture']),
  _Entree('etudiants', 'Étudiants & comptes', Icons.groups_rounded, ['etudiants']),
  _Entree('encaissements', 'Encaissements', Icons.credit_card_rounded, ['caisse']),
  _Entree('impayes', 'Impayés & relances', Icons.mark_email_unread_rounded, ['relances']),
  _Entree('inscriptions', 'Inscriptions & Réinscriptions', Icons.how_to_reg_rounded, ['inscrire']),
  _Entree('depenses', 'Dépenses', Icons.add_card_rounded, ['depenses']),
  _Entree('journal', 'Caisse & Journal', Icons.account_balance_wallet_rounded, ['journal', 'depenses']),
  _Entree('recus', 'Reçus & Rapports', Icons.description_rounded, ['recu', 'rapport']),
  _Entree('parametres', 'Paramètres financiers', Icons.settings_rounded, ['grille', 'grille_lecture']),
  _Entree('personnel', 'Personnel & Salaires', Icons.badge_rounded, ['personnel']),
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
  static const Color _bleuMenu = Color(0xFF0B2A78);
  static const Color _texteMenu = Color(0xFFE6EDFB);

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
    _menu = [
      for (final e in _toutesLesEntrees)
        if (e.actions.any(FinDroits.peut)) e,
    ];
    FinParams.charger();
    await _chargerAnnees();
    if (!mounted) return;
    setState(() => _pret = true);
  }

  // L'année vient de la grille tarifaire (lecture) ; sans ce droit, le serveur choisit l'année en cours.
  Future<void> _chargerAnnees() async {
    if (!(FinDroits.peut('grille') || FinDroits.peut('grille_lecture'))) return;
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
    if (_cle.currentState?.isDrawerOpen == true) Navigator.pop(context);
    if (i == _idx) return;
    setState(() => _idx = i);
  }

  void _allerA(String cle) {
    final i = _menu.indexWhere((e) => e.cle == cle);
    if (i >= 0) _aller(i);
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
        return FinanceVuePage(key: ValueKey('vue$_annee'), annee: _annee, onAller: _allerA);
      case 'etudiants':
        return AdminFinancesEtudiants(key: ValueKey('etu$_annee'), annee: _annee);
      case 'encaissements':
        return FinanceEncaissementsPage(key: ValueKey('enc$_annee'), annee: _annee, onAller: _allerA);
      case 'impayes':
        return FinanceImpayesPage(key: ValueKey('imp$_annee'), annee: _annee);
      case 'inscriptions':
        return FinanceInscriptionsPage(
          key: ValueKey('ins$_annee'),
          annee: _annee,
          annees: _annees,
          onGrille: _menu.any((e) => e.cle == 'grille') ? () => _allerA('grille') : null,
        );
      case 'journal':
        return FinanceCaissePage(key: ValueKey('cai$_annee'), annee: _annee);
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
        return FinanceDepensesPage(key: ValueKey('dep$_annee'), annee: _annee);
      case 'personnel':
        return const FinancePersonnelPage();
      case 'parametres':
        return FinanceParametresPage(key: ValueKey('par$_annee'), annee: _annee);
      case 'recus':
        return FinanceRecusPage(key: ValueKey('rec$_annee'), annee: _annee);
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.of(context).size.width < 900;
    if (_erreur != null) {
      return Scaffold(
        backgroundColor: fkFond,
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
      return const Scaffold(backgroundColor: fkFond, body: Center(child: CircularProgressIndicator()));
    }
    if (_menu.isEmpty) {
      return Scaffold(
        backgroundColor: fkFond,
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
      backgroundColor: fkFond,
      drawer: mobile ? Drawer(backgroundColor: _bleuMenu, child: _sidebar()) : null,
      body: Row(children: [
        if (!mobile) SizedBox(width: 268, child: _sidebar()),
        Expanded(
          child: Column(children: [
            _topbar(mobile),
            Expanded(child: KeyedSubtree(key: ValueKey(courant.cle), child: _page(courant.cle))),
          ]),
        ),
      ]),
    );
  }

  // ── Barre du haut ───────────────────────────────────────────
  Widget _topbar(bool mobile) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: fkBordure, width: 1.2))),
      child: Row(children: [
        if (mobile) IconButton(icon: const Icon(Icons.menu_rounded, color: fkMarine), onPressed: () => _cle.currentState?.openDrawer()),
        if (!mobile && _menu.any((e) => e.cle == 'etudiants'))
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () => _allerA('etudiants'),
                  child: Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: const Color(0xFFEAF1FB), borderRadius: BorderRadius.circular(24)),
                    child: const Row(children: [
                      Icon(Icons.search_rounded, color: fkMarine, size: 21),
                      SizedBox(width: 10),
                      Expanded(child: Text('Rechercher un étudiant…', style: TextStyle(color: finGris, fontSize: 14))),
                    ]),
                  ),
                ),
              ),
            ),
          )
        else
          const Spacer(),
        if (_annees.isNotEmpty)
          PopupMenuButton<String>(
            tooltip: 'Année académique',
            onSelected: (a) => setState(() => _annee = a),
            itemBuilder: (_) => [for (final a in _annees) PopupMenuItem(value: a, child: Text(a))],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: fkBordure)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.calendar_month_rounded, size: 18, color: fkMarine),
                const SizedBox(width: 8),
                Text(_annee ?? '', style: const TextStyle(fontWeight: FontWeight.w800, color: fkMarine)),
                const Icon(Icons.keyboard_arrow_down_rounded, color: fkMarine),
              ]),
            ),
          ),
        const SizedBox(width: 10),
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
            radius: 19,
            backgroundColor: fkBleuVif,
            child: Text(_initiales, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
          ),
        ),
      ]),
    );
  }

  // ── Menu latéral ────────────────────────────────────────────
  Widget _sidebar() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0D2F86), Color(0xFF081F5C)]),
      ),
      child: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
            child: Row(children: [
              const ScolarHubLogo(size: 40, surFondSombre: true),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const ScolarHubTitle(height: 19, surFondSombre: true),
                  Text(
                    EtablissementConfig.instance.nom.isNotEmpty ? EtablissementConfig.instance.nom : 'Finance',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _texteMenu),
                  ),
                ]),
              ),
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), children: [
              for (var i = 0; i < _menu.length; i++) _ligneMenu(i),
            ]),
          ),
          Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 16), color: Colors.white.withValues(alpha: 0.15)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: Colors.white.withValues(alpha: 0.16),
                child: Text(_initiales, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_nomComplet, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.white)),
                  Text(widget.role.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _texteMenu)),
                ]),
              ),
              IconButton(tooltip: 'Déconnexion', onPressed: _deconnexion, icon: const Icon(Icons.logout_rounded, color: Colors.white, size: 22)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _ligneMenu(int i) {
    final e = _menu[i];
    final actif = i == _idx;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: actif ? finJaune : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => _aller(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(children: [
              Icon(e.icone, size: 22, color: actif ? const Color(0xFF0B1E4D) : Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  e.label,
                  style: TextStyle(fontSize: 14, fontWeight: actif ? FontWeight.w800 : FontWeight.w600, color: actif ? const Color(0xFF0B1E4D) : Colors.white, height: 1.2),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
