// lib/admin/finance_impayes_page.dart
// Impayés & relances (d'après la maquette) : étudiants en retard, relances en masse
// (plateforme, WhatsApp, SMS), blocage des notes, dernières relances.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';
import 'admin_finances_etudiants.dart';

class FinanceImpayesPage extends StatefulWidget {
  final String? annee;
  const FinanceImpayesPage({super.key, required this.annee});
  @override
  State<FinanceImpayesPage> createState() => _FinanceImpayesPageState();
}

class _FinanceImpayesPageState extends State<FinanceImpayesPage> {
  List<Map<String, dynamic>> _tous = [];
  Map<String, dynamic> _resume = {};
  bool _charge = true;
  String? _erreur;

  String? _filiere;
  String? _niveau;
  String _statut = 'en_retard'; // en_retard | impayes | partiel
  final Set<String> _sel = {};
  int _page = 0;
  bool _bloquer = true;
  static const int _parPage = 5;

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  Future<void> _recharger() async {
    final res = await Future.wait([
      FinanceService.etudiants(annee: widget.annee),
      FinanceService.relancesResume(),
    ]);
    if (!mounted) return;
    setState(() {
      _charge = false;
      final r = res[0];
      if (r['success'] == true) {
        _tous = ((r['data'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _erreur = null;
      } else {
        _erreur = '${r['message']}';
      }
      if (res[1]['success'] == true) _resume = res[1];
    });
  }

  // ── Données ──────────────────────────────────────────────────
  num _du(Map<String, dynamic> e) => finNum(e['montant_en_retard']) > 0 ? finNum(e['montant_en_retard']) : finNum(e['reste']);

  int? _jours(Map<String, dynamic> e) {
    final d = DateTime.tryParse('${e['en_retard_depuis'] ?? ''}');
    if (d == null) return null;
    final n = DateTime.now().difference(d).inDays;
    return n < 0 ? 0 : n;
  }

  List<Map<String, dynamic>> get _vues {
    final l = _tous.where((e) {
      if (finNum(e['reste']) <= 0) return false;
      if (_filiere != null && '${e['filiere_nom']}' != _filiere) return false;
      if (_niveau != null && '${e['niveau']}' != _niveau) return false;
      if (_statut == 'en_retard') return finNum(e['montant_en_retard']) > 0;
      if (_statut == 'partiel') return e['statut'] == 'partiel';
      return true;
    }).toList();
    l.sort((a, b) {
      final c = (_jours(b) ?? -1).compareTo(_jours(a) ?? -1);
      return c != 0 ? c : _du(b).compareTo(_du(a));
    });
    return l;
  }

  String _dateHeure(dynamic v) {
    final d = DateTime.tryParse('$v')?.toLocal();
    if (d == null) return '';
    String d2(int n) => n.toString().padLeft(2, '0');
    return '${d2(d.day)}/${d2(d.month)}/${d.year} à ${d2(d.hour)}:${d2(d.minute)}';
  }

  String _canaux(dynamic c) {
    final noms = <String>[];
    for (final x in ((c as List?) ?? const [])) {
      if (x == 'notification') noms.add('Plateforme');
      if (x == 'sms') noms.add('SMS');
      if (x == 'whatsapp') noms.add('WhatsApp');
      if (x == 'email') noms.add('E-mail');
    }
    return noms.isEmpty ? 'Plateforme' : noms.join(', ');
  }

  void _rapport() {
    final b = StringBuffer('Matricule;Nom;Prénoms;Filière;Niveau;Montant dû;Reste total;Retard (jours);Statut\n');
    for (final e in _vues) {
      b.writeln([
        e['matricule'], e['nom'], e['prenoms'], e['filiere_nom'], e['niveau'],
        _du(e).round(), finNum(e['reste']).round(), _jours(e) ?? '', libelleStatut('${e['statut']}'),
      ].map((x) => '${x ?? ''}'.replaceAll(';', ',')).join(';'));
    }
    Clipboard.setData(ClipboardData(text: b.toString()));
    finMessage(context, 'Rapport copié (${_vues.length} étudiants). Colle-le dans Excel.');
  }

  // ── Actions ──────────────────────────────────────────────────
  Future<void> _envoyer(List<String> canaux, String libelle) async {
    if (_sel.isEmpty) {
      finMessage(context, "Coche d'abord les étudiants à relancer dans la liste.", erreur: true);
      return;
    }
    final oui = await finConfirmer(context, 'Envoyer la relance ?', '$libelle : ${_sel.length} étudiant(s) sélectionné(s).', oui: 'Envoyer');
    if (!oui || !mounted) return;
    final r = await FinanceService.relancer(ids: _sel.toList(), canaux: canaux, annee: widget.annee);
    if (!mounted) return;
    if (r['success'] != true) {
      finMessage(context, '${r['message']}', erreur: true);
      return;
    }
    final liens = ((r['whatsapp'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (liens.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Messages WhatsApp prêts'),
          content: SizedBox(
            width: 420,
            child: ListView(shrinkWrap: true, children: [
              const Text("WhatsApp s'ouvre pour chaque parent : tu valides l'envoi toi-même, un message à la fois.", style: TextStyle(fontSize: 12.5, color: finGris)),
              const SizedBox(height: 8),
              for (final l in liens)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.chat_rounded, color: finVert),
                  title: Text('${l['nom']}'),
                  trailing: TextButton(onPressed: () => launchUrl(Uri.parse('${l['url']}'), mode: LaunchMode.externalApplication), child: const Text('Ouvrir')),
                ),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer'))],
        ),
      );
    } else {
      finMessage(context, '${r['cibles']} relancé(s) · ${r['notifications']} notification(s) · ${r['sms']} SMS · ${r['emails'] ?? 0} e-mail(s).');
    }
    await _recharger();
  }

  Future<void> _appliquerBlocage() async {
    if (_sel.isEmpty) {
      finMessage(context, "Coche d'abord les étudiants concernés dans la liste.", erreur: true);
      return;
    }
    final oui = await finConfirmer(
      context,
      _bloquer ? "Bloquer l'accès aux notes ?" : "Rétablir l'accès aux notes ?",
      _bloquer
          ? '${_sel.length} étudiant(s) et leurs parents ne verront plus les notes ni le bulletin tant que tu ne les débloques pas.'
          : '${_sel.length} étudiant(s) retrouveront leurs notes et leur bulletin.',
      oui: _bloquer ? 'Bloquer' : 'Rétablir',
      danger: _bloquer,
    );
    if (!oui || !mounted) return;
    final r = await FinanceService.blocage(_sel.toList(), _bloquer, motif: 'Scolarité à régulariser');
    if (!mounted) return;
    finMessage(context, r['success'] == true ? '${r['modifies']} accès modifié(s).' : '${r['message']}', erreur: r['success'] != true);
    await _recharger();
  }

  Future<void> _ouvrirFiche(Map<String, dynamic> e) async {
    await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => FicheFinanceEtudiant(etudiantId: e['id'], annee: widget.annee)));
    _recharger();
  }

  Future<void> _relancerUn(Map<String, dynamic> e) async {
    await ouvrirRelance(context, ids: [e['id']], nb: 1, annee: widget.annee);
    _recharger();
  }

  Future<void> _bloquerUn(Map<String, dynamic> e) async {
    final bloque = e['bloque'] == true;
    final r = await FinanceService.blocage([e['id']], !bloque, motif: 'Scolarité à régulariser');
    if (!mounted) return;
    finMessage(context, r['success'] == true ? (bloque ? 'Accès rétabli.' : 'Accès aux notes bloqué.') : '${r['message']}', erreur: r['success'] != true);
    _recharger();
  }

  void _toutVoir() {
    final liste = ((_resume['recentes'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Dernières relances'),
        content: SizedBox(
          width: 480,
          child: liste.isEmpty
              ? const Text('Aucune relance envoyée.')
              : ListView(shrinkWrap: true, children: [for (final r in liste) _ligneRelance(r)]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer'))],
      ),
    );
  }

  // ═══ Interface ═══════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    if (_charge) return const Center(child: CircularProgressIndicator());
    return Container(
      color: fkFond,
      child: LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 1000;
        final actions = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _panneauActions(),
          const SizedBox(height: 14),
          _panneauDecisions(),
        ]);
        return ListView(padding: EdgeInsets.all(c.maxWidth < 700 ? 12 : 22), children: [
          FkEntete(
            icone: Icons.mark_email_unread_rounded,
            titre: 'Impayés & relances',
            sousTitre: 'Gérez les étudiants en retard et envoyez des rappels. Année ${widget.annee ?? ''}.',
            libelleBouton: 'Rapport des impayés',
            iconeBouton: Icons.bar_chart_rounded,
            onBouton: _rapport,
          ),
          if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_erreur!, style: const TextStyle(color: finRouge))),
          const SizedBox(height: 16),
          _kpis(),
          const SizedBox(height: 16),
          _filtres(),
          const SizedBox(height: 16),
          if (large)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _panneauListe()),
              const SizedBox(width: 16),
              SizedBox(width: 340, child: actions),
            ])
          else ...[
            _panneauListe(),
            const SizedBox(height: 14),
            actions,
          ],
          const SizedBox(height: 16),
          if (large)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _panneauAnciennete()),
              const SizedBox(width: 16),
              Expanded(child: _panneauRelances()),
            ])
          else ...[
            _panneauAnciennete(),
            const SizedBox(height: 14),
            _panneauRelances(),
          ],
        ]);
      }),
    );
  }

  Widget _kpis() {
    final retard = _tous.where((e) => finNum(e['montant_en_retard']) > 0).toList();
    final montant = retard.fold<num>(0, (s, e) => s + finNum(e['montant_en_retard']));
    final pct = _tous.isEmpty ? 0 : retard.length / _tous.length * 100;
    return FkRangeeKpi(cartes: [
      FkKpi(icone: Icons.groups_rounded, couleur: finRouge, fond: const Color(0xFFFFE4E4), titre: 'Étudiants en retard', valeur: '${retard.length}', note: '≈ ${pct.toStringAsFixed(1)} % des inscrits'),
      FkKpi(icone: Icons.savings_rounded, couleur: finOrange, fond: const Color(0xFFFFEBC9), titre: 'Montant dû', valeur: fcfa(montant), note: 'Retards échus uniquement'),
      FkKpi(icone: Icons.check_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: 'Rappels envoyés', valeur: '${_resume['semaine'] ?? 0}', note: 'Cette semaine'),
      FkKpi(icone: Icons.chat_rounded, couleur: const Color(0xFF6D4AFF), fond: const Color(0xFFE6E0FF), titre: 'Messages WhatsApp', valeur: '${_resume['whatsapp'] ?? 0}', note: 'Préparés cette semaine'),
    ]);
  }

  Widget _filtres() {
    final filieres = _tous.map((e) => '${e['filiere_nom'] ?? ''}').where((x) => x.isNotEmpty).toSet().toList()..sort();
    final niveaux = _tous.map((e) => '${e['niveau'] ?? ''}').where((x) => x.isNotEmpty).toSet().toList()..sort();
    Widget champ(Widget w) => SizedBox(width: 200, child: w);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: fkBordure)),
      child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
        champ(FkChamp(libelle: 'Année académique', valeur: widget.annee ?? '—')),
        champ(FkSelect<String>(libelle: 'Filière', valeur: _filiere ?? '__tous__', options: ['__tous__', ...filieres], texte: (v) => v == '__tous__' ? 'Toutes' : v, onChange: (v) => setState(() {
              _filiere = v == '__tous__' ? null : v;
              _page = 0;
            }))),
        champ(FkSelect<String>(libelle: 'Niveau', valeur: _niveau ?? '__tous__', options: ['__tous__', ...niveaux], texte: (v) => v == '__tous__' ? 'Tous' : v, onChange: (v) => setState(() {
              _niveau = v == '__tous__' ? null : v;
              _page = 0;
            }))),
        champ(FkSelect<String>(
          libelle: 'Statut',
          valeur: _statut,
          options: const ['en_retard', 'partiel', 'impayes'],
          icone: Icons.error_rounded,
          texte: (v) => v == 'en_retard' ? 'En retard' : (v == 'partiel' ? 'Partiel' : 'Tous les impayés'),
          onChange: (v) => setState(() {
            _statut = v;
            _page = 0;
          }),
        )),
        FilledButton.icon(
          onPressed: () {
            setState(() => _charge = true);
            _recharger();
          },
          icon: const Icon(Icons.search_rounded, size: 18),
          label: const Text('Rechercher'),
          style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15)),
        ),
        OutlinedButton.icon(
          onPressed: () => setState(() {
            _filiere = null;
            _niveau = null;
            _statut = 'en_retard';
            _page = 0;
          }),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Réinitialiser'),
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15), foregroundColor: fkMarine, side: const BorderSide(color: fkBordure)),
        ),
      ]),
    );
  }

  Widget _panneauListe() {
    final tous = _vues;
    final pages = (tous.length / _parPage).ceil().clamp(1, 9999);
    final page = _page.clamp(0, pages - 1);
    final debut = page * _parPage;
    final vue = tous.skip(debut).take(_parPage).toList();
    final toutChoisi = tous.isNotEmpty && tous.every((e) => _sel.contains('${e['id']}'));
    final numeros = <int>{0, pages - 1, page - 1, page, page + 1}.where((p) => p >= 0 && p < pages).toList()..sort();
    final boutons = <Widget>[];
    for (var i = 0; i < numeros.length; i++) {
      if (i > 0 && numeros[i] - numeros[i - 1] > 1) boutons.add(const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('…')));
      final p = numeros[i];
      boutons.add(InkWell(
        onTap: () => setState(() => _page = p),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: p == page ? fkBleuVif : Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: fkBordure)),
          child: Text('${p + 1}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p == page ? Colors.white : fkMarine)),
        ),
      ));
    }
    return FkPanneau(
      titre: 'Liste des étudiants en impayé (${tous.length})',
      icone: Icons.groups_rounded,
      padding: EdgeInsets.zero,
      action: OutlinedButton.icon(
        onPressed: tous.isEmpty
            ? null
            : () => setState(() {
                  if (toutChoisi) {
                    _sel.removeAll(tous.map((e) => '${e['id']}'));
                  } else {
                    _sel.addAll(tous.map((e) => '${e['id']}'));
                  }
                }),
        icon: Icon(toutChoisi ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 17, color: Colors.white),
        label: Text(toutChoisi ? 'Tout désélectionner' : 'Tout sélectionner', style: const TextStyle(color: Colors.white, fontSize: 12.5)),
        style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white54)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FkTableau(
          colonnes: const ['', '#', 'Étudiant', 'Filière / Niveau', 'Montant dû', 'Retard depuis', 'Statut', 'Actions'],
          poids: const [1, 1, 4, 3, 3, 3, 2, 3],
          largeurMin: 820,
          vide: 'Aucun étudiant en impayé avec ces filtres.',
          lignes: [
            for (var i = 0; i < vue.length; i++)
              [
                Checkbox(
                  value: _sel.contains('${vue[i]['id']}'),
                  visualDensity: VisualDensity.compact,
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      _sel.add('${vue[i]['id']}');
                    } else {
                      _sel.remove('${vue[i]['id']}');
                    }
                  }),
                ),
                fkCell('${debut + i + 1}'),
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    Flexible(child: fkCell('${'${vue[i]['nom'] ?? ''}'.toUpperCase()} ${vue[i]['prenoms'] ?? ''}', gras: true)),
                    if (vue[i]['bloque'] == true) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.lock_rounded, size: 14, color: finRouge)),
                  ]),
                  Text('${vue[i]['matricule'] ?? ''}', style: const TextStyle(fontSize: 11, color: finGris)),
                ]),
                fkCell('${vue[i]['filiere_nom'] ?? ''} / ${vue[i]['niveau'] ?? ''}'),
                fkCell(fcfa(_du(vue[i])), gras: true),
                fkCell(_jours(vue[i]) == null ? '—' : '${_jours(vue[i])} jours'),
                _pastille(vue[i]),
                _menuActions(vue[i]),
              ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 8, children: [
            Text(
              tous.isEmpty ? 'Aucune entrée · ${_sel.length} sélectionné(s)' : 'Affichage de ${debut + 1} à ${debut + vue.length} sur ${tous.length} étudiants · ${_sel.length} sélectionné(s)',
              style: const TextStyle(fontSize: 12.5, color: finTexte),
            ),
            Row(mainAxisSize: MainAxisSize.min, children: [
              InkWell(onTap: page > 0 ? () => setState(() => _page = page - 1) : null, child: Icon(Icons.chevron_left_rounded, color: page > 0 ? fkMarine : finGris)),
              ...boutons,
              InkWell(onTap: page < pages - 1 ? () => setState(() => _page = page + 1) : null, child: Icon(Icons.chevron_right_rounded, color: page < pages - 1 ? fkMarine : finGris)),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _pastille(Map<String, dynamic> e) {
    if (finNum(e['montant_en_retard']) > 0) return FkEtiquette.rouge('En retard');
    if (e['statut'] == 'partiel') return FkEtiquette.orange('Partiel');
    return FkEtiquette.gris('À échoir');
  }

  Widget _menuActions(Map<String, dynamic> e) {
    return PopupMenuButton<String>(
      onSelected: (v) {
        if (v == 'fiche') _ouvrirFiche(e);
        if (v == 'relancer') _relancerUn(e);
        if (v == 'bloquer') _bloquerUn(e);
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'fiche', child: Text('Voir la fiche')),
        if (FinDroits.peut('relances')) const PopupMenuItem(value: 'relancer', child: Text('Relancer')),
        if (FinDroits.peut('blocage')) PopupMenuItem(value: 'bloquer', child: Text(e['bloque'] == true ? "Rétablir l'accès" : 'Bloquer les notes')),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          Text('Actions', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          Icon(Icons.keyboard_arrow_down_rounded, size: 18),
        ]),
      ),
    );
  }

  Widget _gros(IconData i, String t, String sous, Color fond, VoidCallback onTap, {bool contour = false, bool actif = true}) {
    final texte = contour ? fkBleuVif : Colors.white;
    return Material(
      color: contour ? Colors.white : fond,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: actif ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: contour ? Border.all(color: fkBleuVif, width: 1.5) : null),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(i, color: texte, size: 24),
            const SizedBox(width: 10),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(t, style: TextStyle(color: texte, fontWeight: FontWeight.w800, fontSize: 13.5)),
                Text(sous, style: TextStyle(color: texte.withValues(alpha: 0.9), fontSize: 12)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _panneauActions() {
    if (!FinDroits.peut('relances')) {
      return const FkPanneau(titre: 'Actions de relance', icone: Icons.send_rounded, child: Text("Tu n'as pas le droit d'envoyer des relances.", style: TextStyle(color: finGris)));
    }
    return FkPanneau(
      titre: 'Actions de relance',
      icone: Icons.send_rounded,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _gros(Icons.notifications_active_rounded, 'Envoyer un rappel', '(Plateforme)', fkBleuVif, () => _envoyer(['notification'], 'Rappel sur la plateforme')),
        const SizedBox(height: 10),
        _gros(Icons.chat_rounded, 'Envoyer un message WhatsApp', '(aux parents)', const Color(0xFF16A34A), () => _envoyer(['whatsapp'], 'Message WhatsApp aux parents')),
        const SizedBox(height: 10),
        _gros(Icons.sms_rounded, 'Envoyer un SMS', '(aux parents)', fkBleuVif, () => _envoyer(['sms'], 'SMS aux parents'), contour: true),
        const SizedBox(height: 10),
        _gros(Icons.email_rounded, 'Envoyer un e-mail', '(étudiant et parents)', fkBleuVif, () => _envoyer(['email'], 'E-mail à l\'étudiant et aux parents'), contour: true),
        const SizedBox(height: 8),
        Text(
          _sel.isEmpty ? 'Coche des étudiants dans la liste pour les relancer.' : '${_sel.length} étudiant(s) sélectionné(s).',
          style: const TextStyle(fontSize: 12, color: finGris),
        ),
      ]),
    );
  }

  Widget _panneauDecisions() {
    final peut = FinDroits.peut('blocage');
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: fkBordure)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: const BoxDecoration(color: Color(0xFFFFEBA8), borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
          child: const Row(children: [
            Icon(Icons.warning_amber_rounded, color: fkMarine),
            SizedBox(width: 8),
            Text('Décisions administratives', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: fkMarine)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: peut
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Expanded(child: Text('Blocage des notes et bulletins', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))),
                    Switch(value: _bloquer, onChanged: (v) => setState(() => _bloquer = v)),
                  ]),
                  Text(
                    _bloquer ? "Tu peux bloquer l'accès aux notes pour les étudiants en retard." : "Tu peux rétablir l'accès aux notes des étudiants cochés.",
                    style: const TextStyle(fontSize: 12.5, color: finGris),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: FilledButton.icon(
                    onPressed: _appliquerBlocage,
                    icon: Icon(_bloquer ? Icons.lock_rounded : Icons.lock_open_rounded, size: 18),
                    label: Text(_bloquer ? 'Appliquer le blocage (sélectionnés)' : "Rétablir l'accès (sélectionnés)"),
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF5B800), foregroundColor: fkMarine, padding: const EdgeInsets.symmetric(vertical: 14)),
                  )),
                ])
              : const Text("Seul le Responsable Finance peut bloquer l'accès aux notes.", style: TextStyle(color: finGris)),
        ),
      ]),
    );
  }

  Widget _panneauAnciennete() {
    final retard = _tous.where((e) => finNum(e['montant_en_retard']) > 0).toList();
    final tranches = <String, int>{'0 – 30 jours': 0, '31 – 60 jours': 0, '61 – 90 jours': 0, 'Plus de 90 jours': 0};
    for (final e in retard) {
      final j = _jours(e) ?? 0;
      final k = j <= 30 ? '0 – 30 jours' : (j <= 60 ? '31 – 60 jours' : (j <= 90 ? '61 – 90 jours' : 'Plus de 90 jours'));
      tranches[k] = tranches[k]! + 1;
    }
    final max = tranches.values.fold<int>(1, (a, b) => b > a ? b : a);
    return FkPanneau(
      titre: 'Ancienneté des retards',
      icone: Icons.bar_chart_rounded,
      child: Column(children: [
        for (final e in tranches.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              SizedBox(width: 120, child: Text(e.key, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
              Expanded(
                child: LayoutBuilder(builder: (context, c) => Stack(children: [
                  Container(height: 16, decoration: BoxDecoration(color: const Color(0xFFE5ECF6), borderRadius: BorderRadius.circular(8))),
                  Container(height: 16, width: c.maxWidth * e.value / max, decoration: BoxDecoration(color: fkBleuVif, borderRadius: BorderRadius.circular(8))),
                ])),
              ),
              SizedBox(width: 40, child: Text('${e.value}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800))),
            ]),
          ),
        const Align(alignment: Alignment.centerLeft, child: Text("Nombre d'étudiants en retard selon l'ancienneté de leur plus vieille échéance.", style: TextStyle(fontSize: 11.5, color: finGris))),
      ]),
    );
  }

  Widget _ligneRelance(Map<String, dynamic> r) {
    final nom = '${'${r['nom'] ?? ''}'.toUpperCase()} ${r['prenoms'] ?? ''}'.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.campaign_rounded, size: 20, color: fkMarine),
        const SizedBox(width: 10),
        Expanded(child: Text('Rappel envoyé à ${nom.isEmpty ? 'un étudiant' : nom} (${_canaux(r['canaux'])}) – ${_dateHeure(r['created_at'])}', style: const TextStyle(fontSize: 13))),
      ]),
    );
  }

  Widget _panneauRelances() {
    final liste = ((_resume['recentes'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).take(4).toList();
    return FkPanneau(
      titre: 'Dernières relances',
      icone: Icons.mark_email_read_rounded,
      action: TextButton(onPressed: _toutVoir, child: const Text('Voir tout →', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
      child: liste.isEmpty
          ? const Text('Aucune relance envoyée pour le moment.', style: TextStyle(color: finGris))
          : Column(children: [for (final r in liste) _ligneRelance(r)]),
    );
  }
}
