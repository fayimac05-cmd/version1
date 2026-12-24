// lib/admin/finance_personnel_page.dart
// Personnel & Salaires (d'après la maquette) : liste du personnel, fiche employé,
// historique des salaires, bulletin, calcul et versement des salaires.
// Catégories : administration (salaire mensuel), professeurs (taux horaire),
// vigiles et ménagères (salaire mensuel).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';
import '../widgets/scolarhub_logo.dart';
import 'finance_personnel_rh.dart';

const _categories = {'administration': 'Administration', 'professeur': 'Professeur', 'vigile_menagere': 'Vigile & ménagère'};
const _moisNoms = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];

String _libMois(String m) {
  final p = m.split('-');
  if (p.length != 2) return m;
  final i = int.tryParse(p[1]) ?? 1;
  return '${_moisNoms[(i - 1).clamp(0, 11).toInt()]} ${p[0]}';
}

String _libMoisCourt(String m) {
  final p = m.split('-');
  if (p.length != 2) return m;
  const courts = ['Janv.', 'Févr.', 'Mars', 'Avr.', 'Mai', 'Juin', 'Juil.', 'Août', 'Sept.', 'Oct.', 'Nov.', 'Déc.'];
  final i = int.tryParse(p[1]) ?? 1;
  return '${courts[(i - 1).clamp(0, 11).toInt()]} ${p[0]}';
}

String _moisPlus(String m, int d) {
  final p = m.split('-');
  var y = int.parse(p[0]);
  var mo = int.parse(p[1]) + d;
  while (mo > 12) {
    mo -= 12;
    y += 1;
  }
  while (mo < 1) {
    mo += 12;
    y -= 1;
  }
  return '$y-${mo.toString().padLeft(2, '0')}';
}

String _jourFr(dynamic iso) {
  final d = DateTime.tryParse('$iso');
  if (d == null) return '—';
  String d2(int n) => n.toString().padLeft(2, '0');
  return '${d2(d.day)}/${d2(d.month)}/${d.year}';
}

class FinancePersonnelPage extends StatefulWidget {
  const FinancePersonnelPage({super.key});
  @override
  State<FinancePersonnelPage> createState() => _FinancePersonnelPageState();
}

class _FinancePersonnelPageState extends State<FinancePersonnelPage> {
  late String _mois;
  int _onglet = 0; // 0 Salaires · 1 Avances · 2 Congés · 3 Évaluations
  List<Map<String, dynamic>> _employes = [];
  Map<String, dynamic> _kpis = {};
  bool _charge = true;
  String? _erreur;

  final _q = TextEditingController();
  String _cat = 'tous';
  int _page = 0;
  static const _parPage = 6;

  dynamic _selId;
  List<Map<String, dynamic>> _salaires = [];
  bool _toutHistorique = false;
  Map<String, dynamic>? _bulletin;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _mois = '${n.year}-${n.month.toString().padLeft(2, '0')}';
    _recharger();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _liste(dynamic v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _recharger() async {
    final r = await FinanceService.personnel(_mois);
    if (!mounted) return;
    if (r['success'] != true) {
      setState(() {
        _charge = false;
        _erreur = '${r['message']}';
      });
      return;
    }
    setState(() {
      _charge = false;
      _erreur = null;
      _employes = _liste(r['employes']);
      _kpis = Map<String, dynamic>.from(r['kpis'] as Map);
      if (_selId == null || !_employes.any((e) => '${e['id']}' == '$_selId')) _selId = _employes.isEmpty ? null : _employes.first['id'];
    });
    await _chargerSalaires();
  }

  Future<void> _chargerSalaires() async {
    if (_selId == null) {
      setState(() {
        _salaires = [];
        _bulletin = null;
      });
      return;
    }
    final r = await FinanceService.salairesEmploye(_selId);
    if (!mounted) return;
    final l = r['success'] == true ? _liste(r['data']) : <Map<String, dynamic>>[];
    setState(() {
      _salaires = l;
      _bulletin = l.isEmpty ? null : l.firstWhere((s) => s['mois'] == _mois, orElse: () => l.first);
    });
  }

  Map<String, dynamic>? get _sel {
    for (final e in _employes) {
      if ('${e['id']}' == '$_selId') return e;
    }
    return null;
  }

  List<Map<String, dynamic>> get _filtre {
    final q = _q.text.trim().toLowerCase();
    return _employes.where((e) {
      if (_cat != 'tous' && e['categorie'] != _cat) return false;
      if (q.isEmpty) return true;
      return '${e['nom']} ${e['prenoms']} ${e['poste']} ${e['service']} ${e['matricule']}'.toLowerCase().contains(q);
    }).toList();
  }

  String _salaireTexte(Map<String, dynamic> e) => finNum(e['salaire']) <= 0 ? 'À définir' : e['mode_paiement'] == 'horaire' ? '${fcfa(e['salaire'], unite: false)} FCFA/h' : fcfa(e['salaire']);

  void _choisir(Map<String, dynamic> e) {
    setState(() {
      _selId = e['id'];
      _toutHistorique = false;
    });
    _chargerSalaires();
  }

  // ── Actions ─────────────────────────────────────────────────
  Future<void> _formulaire([Map<String, dynamic>? e]) async {
    final ok = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => _FormEmploye(employe: e));
    if (ok == true) {
      await _recharger();
    }
  }

  Future<void> _supprimer(Map<String, dynamic> e) async {
    final oui = await finConfirmer(context, 'Supprimer cet employé ?', '${e['prenoms']} ${e['nom']} — s\'il a déjà des salaires, il sera seulement désactivé.', oui: 'Supprimer', danger: true);
    if (oui != true) return;
    final r = await FinanceService.supprimerEmploye(e['id']);
    if (!mounted) return;
    if (r['success'] == true) {
      finMessage(context, r['desactive'] == true ? 'Employé désactivé (il a des salaires enregistrés).' : 'Employé supprimé.');
      if ('${e['id']}' == '$_selId') _selId = null;
      await _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _importer() async {
    final n = (_kpis['a_importer'] as num?)?.toInt() ?? 0;
    final oui = await finConfirmer(context, 'Importer les comptes existants ?', "$n compte(s) d'administrateurs et de professeurs seront ajoutés au personnel. Les salaires restent « À définir » : tu les renseignes ensuite avec le bouton de modification.", oui: 'Importer');
    if (oui != true) return;
    final r = await FinanceService.importerComptes();
    if (!mounted) return;
    if (r['success'] == true) {
      finMessage(context, '${r['importes']} compte(s) ajouté(s) au personnel.');
      await _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _calculer() async {
    final ok = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => _EditeurSalaires(mois: _mois));
    if (ok == true) await _recharger();
  }

  Future<void> _verser() async {
    final nb = (_kpis['nb_calcules'] as num?)?.toInt() ?? 0;
    if (nb == 0) {
      finMessage(context, "Aucun salaire calculé à verser pour ${_libMois(_mois)}. Clique d'abord sur « Calculer les salaires ».", erreur: true);
      return;
    }
    var mode = 'especes';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, maj) => AlertDialog(
          title: Text('Verser les salaires de ${_libMois(_mois)}'),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$nb salaire(s) calculé(s) seront marqués « Payé ». Chaque versement est ajouté aux dépenses (catégorie Salaires).'),
              const SizedBox(height: 12),
              FkSelect<String>(libelle: 'Mode de paiement', valeur: mode, options: const ['especes', 'virement', 'orange_money', 'moov_money', 'wave', 'cheque'], texte: (v) => kModes[v] ?? v, onChange: (v) => maj(() => mode = v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Verser')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final r = await FinanceService.verserSalaires(_mois, mode);
    if (!mounted) return;
    if (r['success'] == true) {
      finMessage(context, '${r['verses']} salaire(s) versé(s) : ${fcfa(r['total'])}.');
      await _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _exporterListe() async {
    String c(dynamic v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
    final b = StringBuffer('Matricule;Nom;Prénoms;Catégorie;Poste;Service;Téléphone;Email;Recrutement;Paiement;Salaire/Taux;Statut\n');
    for (final e in _filtre) {
      b.writeln([c(e['matricule']), c(e['nom']), c(e['prenoms']), _categories[e['categorie']] ?? '', c(e['poste']), c(e['service']), c(e['telephone']), c(e['email']), _jourFr(e['date_recrutement']), e['mode_paiement'] == 'horaire' ? 'Horaire' : 'Mensuel', finNum(e['salaire']).round(), e['statut']].join(';'));
    }
    await Clipboard.setData(ClipboardData(text: b.toString()));
    if (mounted) finMessage(context, 'Liste copiée : colle-la dans Excel (Ctrl+V).');
  }

  // ── PDF ─────────────────────────────────────────────────────
  Future<void> _pdfChoix(String nom, pw.Document doc) async {
    final octets = await doc.save();
    if (!mounted) return;
    final d = DateTime.now();
    String d2(int n) => n.toString().padLeft(2, '0');
    final fichier = '${finL1(nom).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}_${d.year}-${d2(d.month)}-${d2(d.day)}.pdf';
    final choix = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(nom),
        content: const Text('Que voulez-vous faire avec ce document ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          OutlinedButton.icon(onPressed: () => Navigator.pop(ctx, 'pdf'), icon: const Icon(Icons.download_rounded, size: 18), label: const Text('Télécharger PDF')),
          FilledButton.icon(onPressed: () => Navigator.pop(ctx, 'imprimer'), icon: const Icon(Icons.print_rounded, size: 18), label: const Text('Imprimer')),
        ],
      ),
    );
    if (choix == 'pdf') {
      await Printing.sharePdf(bytes: octets, filename: fichier);
    } else if (choix == 'imprimer') {
      await Printing.layoutPdf(onLayout: (_) async => octets, name: fichier);
    }
  }

  pw.Widget _cellule(String t, {bool gras = false, pw.TextAlign? align}) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: pw.Text(finL1(t), textAlign: align, style: pw.TextStyle(fontSize: 9, fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal)),
      );

  Future<void> _pdfBulletin() async {
    final e = _sel;
    final s = _bulletin;
    if (e == null || s == null) return;
    final doc = pw.Document();
    final horaire = e['mode_paiement'] == 'horaire';
    final lignes = <List<String>>[
      [horaire ? 'Heures effectuees (${s['heures']} h x ${fcfa(e['salaire'], unite: false)})' : 'Salaire de base', fcfa(s['base'], unite: false)],
      ['Primes', fcfa(s['primes'], unite: false)],
      ['Total brut', fcfa(s['brut'], unite: false)],
      ['Retenues (absences, avances, conges...)', fcfa(s['retenues_total'] ?? s['retenues'], unite: false)],
      ['NET A PAYER', fcfa(s['net'], unite: false)],
    ];
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(26),
      build: (c) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('ScolarHub - Bulletin de salaire', style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        pw.Text(finL1(_libMois('${s['mois']}')), style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
        pw.SizedBox(height: 12),
        pw.Text(finL1('Employe : ${e['prenoms']} ${e['nom']}   (${e['matricule']})'), style: const pw.TextStyle(fontSize: 10)),
        pw.Text(finL1('Poste : ${e['poste']}   -   Service : ${e['service']}'), style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 10),
        pw.Table(border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey600), columnWidths: {0: const pw.FlexColumnWidth(3), 1: const pw.FlexColumnWidth(1.4)}, children: [
          pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey300), children: [_cellule('Elements', gras: true), _cellule('Montant (FCFA)', gras: true, align: pw.TextAlign.right)]),
          for (final l in lignes) pw.TableRow(children: [_cellule(l[0], gras: l[0] == 'Total brut' || l[0] == 'NET A PAYER'), _cellule(l[1], gras: l[0] == 'Total brut' || l[0] == 'NET A PAYER', align: pw.TextAlign.right)]),
        ]),
        pw.SizedBox(height: 10),
        pw.Text(finL1('Statut : ${s['statut'] == 'paye' ? 'Paye' : 'Calcule (non verse)'}'), style: const pw.TextStyle(fontSize: 10)),
        pw.Spacer(),
        pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('La Direction', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold))),
      ]),
    ));
    await _pdfChoix('Bulletin de salaire ${e['nom']} ${s['mois']}', doc);
  }

  Future<void> _etatDePaie() async {
    final r = await FinanceService.salairesMois(_mois);
    if (!mounted) return;
    if (r['success'] != true) {
      finMessage(context, '${r['message']}', erreur: true);
      return;
    }
    final l = _liste(r['lignes']).where((x) => x['ligne']['statut'] != null).toList();
    if (l.isEmpty) {
      finMessage(context, "Aucun salaire calculé pour ${_libMois(_mois)}.", erreur: true);
      return;
    }
    num brut = 0, ret = 0, net = 0;
    for (final x in l) {
      brut += finNum(x['ligne']['brut']);
      ret += finNum(x['ligne']['retenues_total'] ?? x['ligne']['retenues']);
      net += finNum(x['ligne']['net']);
    }
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      build: (c) => [
        pw.Text('Etat de paie - ${finL1(_libMois(_mois))}', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.Text(finL1('${l.length} employes  -  Brut ${fcfa(brut)}  -  Retenues ${fcfa(ret)}  -  Net ${fcfa(net)}'), style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
        pw.SizedBox(height: 10),
        pw.Table(border: pw.TableBorder.all(width: 0.4, color: PdfColors.grey500), children: [
          pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey300), children: [for (final t in ['Matricule', 'Nom', 'Poste', 'Categorie', 'Base', 'Primes', 'Brut', 'Retenues', 'Net', 'Statut']) _cellule(t, gras: true)]),
          for (final x in l)
            pw.TableRow(children: [
              _cellule('${x['employe']['matricule']}'),
              _cellule('${x['employe']['prenoms']} ${x['employe']['nom']}'),
              _cellule('${x['employe']['poste']}'),
              _cellule(_categories['${x['employe']['categorie']}'] ?? ''),
              _cellule(fcfa(x['ligne']['base'], unite: false)),
              _cellule(fcfa(x['ligne']['primes'], unite: false)),
              _cellule(fcfa(x['ligne']['brut'], unite: false)),
              _cellule(fcfa(x['ligne']['retenues_total'] ?? x['ligne']['retenues'], unite: false)),
              _cellule(fcfa(x['ligne']['net'], unite: false), gras: true),
              _cellule(x['ligne']['statut'] == 'paye' ? 'Paye' : 'Calcule'),
            ]),
        ]),
      ],
    ));
    await _pdfChoix('Etat de paie ${_mois}', doc);
  }

  // ═══ Interface ═══════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    if (_charge) return const Center(child: CircularProgressIndicator());
    if (_erreur != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_erreur!, style: const TextStyle(color: finRouge)),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: () {
                setState(() => _charge = true);
                _recharger();
              },
              child: const Text('Réessayer')),
        ]),
      );
    }
    return Container(
      color: fkFond,
      child: LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 1100;
        final liste = _panneauListe();
        final fiche = _panneauFiche();
        return RefreshIndicator(
          onRefresh: _recharger,
          child: ListView(padding: EdgeInsets.all(c.maxWidth < 700 ? 12 : 22), children: [
            FkEntete(
              icone: Icons.groups_rounded,
              titre: 'Personnel & Salaires',
              sousTitre: 'Gérez votre personnel, calculez et suivez les salaires.',
              libelleBouton: 'Nouvel employé',
              iconeBouton: Icons.add_rounded,
              onBouton: () => _formulaire(),
            ),
            const SizedBox(height: 12),
            _barreOnglets(),
            const SizedBox(height: 12),
            if (_onglet == 1) PersonnelAvancesTab(key: const ValueKey('avances'), employes: _employes)
            else if (_onglet == 2) PersonnelCongesTab(key: const ValueKey('conges'), employes: _employes)
            else if (_onglet == 3) PersonnelEvaluationsTab(key: const ValueKey('evaluations'), employes: _employes)
            else ...[
              _selecteurMois(),
              const SizedBox(height: 12),
              if (((_kpis['a_importer'] as num?)?.toInt() ?? 0) > 0) ...[_bandeauImport(), const SizedBox(height: 12)],
              _kpiRangee(),
              const SizedBox(height: 16),
              if (large)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 7, child: liste), const SizedBox(width: 16), Expanded(flex: 3, child: fiche)])
              else ...[liste, const SizedBox(height: 14), fiche],
              const SizedBox(height: 16),
              if (large)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 4, child: _panneauHistorique()), const SizedBox(width: 16), Expanded(flex: 4, child: _panneauBulletin()), const SizedBox(width: 16), Expanded(flex: 3, child: _panneauActions())])
              else ...[_panneauHistorique(), const SizedBox(height: 14), _panneauBulletin(), const SizedBox(height: 14), _panneauActions()],
            ],
          ]),
        );
      }),
    );
  }

  Widget _barreOnglets() {
    const noms = ['Salaires', 'Avances', 'Congés', 'Évaluations'];
    const icones = [Icons.payments_rounded, Icons.request_quote_rounded, Icons.beach_access_rounded, Icons.fact_check_rounded];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (var i = 0; i < noms.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => setState(() => _onglet = i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: _onglet == i ? fkMarine : Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: _onglet == i ? fkMarine : fkBordure),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icones[i], size: 18, color: _onglet == i ? Colors.white : fkMarine),
                  const SizedBox(width: 8),
                  Text(noms[i], style: TextStyle(fontWeight: FontWeight.w800, color: _onglet == i ? Colors.white : fkMarine)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _bandeauImport() {
    final n = (_kpis['a_importer'] as num?)?.toInt() ?? 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFE3EEFF), borderRadius: BorderRadius.circular(10), border: Border.all(color: fkBleuVif.withValues(alpha: 0.4))),
      child: Row(children: [
        const Icon(Icons.group_add_rounded, color: fkBleuVif),
        const SizedBox(width: 10),
        Expanded(child: Text("$n compte${n > 1 ? 's' : ''} existant${n > 1 ? 's' : ''} (administration, professeurs) ne ${n > 1 ? 'sont' : 'est'} pas encore dans le personnel.", style: const TextStyle(fontWeight: FontWeight.w700))),
        const SizedBox(width: 10),
        FilledButton.icon(onPressed: _importer, icon: const Icon(Icons.download_done_rounded, size: 18), label: const Text('Importer les comptes')),
      ]),
    );
  }

  Widget _selecteurMois() {
    return Row(children: [
      const Text('Mois :', style: TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(width: 8),
      IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: () {
            setState(() => _mois = _moisPlus(_mois, -1));
            _recharger();
          }),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
        child: Text(_libMois(_mois), style: const TextStyle(fontWeight: FontWeight.w800, color: fkMarine)),
      ),
      IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: () {
            setState(() => _mois = _moisPlus(_mois, 1));
            _recharger();
          }),
    ]);
  }

  Widget _kpiRangee() {
    final total = (_kpis['total'] as num?)?.toInt() ?? 0;
    final actifs = (_kpis['actifs'] as num?)?.toInt() ?? 0;
    final estimee = _kpis['masse_estimee'] == true;
    final abs = (_kpis['absences_mois'] as num?)?.toInt() ?? 0;
    final calc = (_kpis['nb_calcules'] as num?)?.toInt() ?? 0;
    final payes = (_kpis['nb_payes'] as num?)?.toInt() ?? 0;
    return FkRangeeKpi(cartes: [
      FkKpi(icone: Icons.groups_rounded, couleur: fkBleuVif, fond: const Color(0xFFE3EEFF), titre: 'Total employés', valeur: '$total', note: '$actifs actif${actifs > 1 ? 's' : ''}'),
      FkKpi(icone: Icons.account_balance_wallet_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: 'Masse salariale (mois)', valeur: fcfa(_kpis['masse_mois'] ?? 0), note: estimee ? 'Estimée (salaires mensuels fixes)' : '$payes payé(s), $calc à verser'),
      FkKpi(icone: Icons.event_busy_rounded, couleur: finOrange, fond: const Color(0xFFFFEFD6), titre: 'Absences ce mois', valeur: '$abs', note: 'jour${abs > 1 ? 's' : ''} cumulé${abs > 1 ? 's' : ''}'),
      FkKpi(icone: Icons.emoji_events_rounded, couleur: const Color(0xFF6D4AFF), fond: const Color(0xFFEDE6FF), titre: 'Primes versées', valeur: fcfa(_kpis['primes_mois'] ?? 0), note: 'Ce mois'),
    ]);
  }

  // ── Liste du personnel ──────────────────────────────────────
  Widget _panneauListe() {
    final f = _filtre;
    final pages = (f.length / _parPage).ceil().clamp(1, 9999).toInt();
    final page = _page.clamp(0, pages - 1).toInt();
    final vue = f.skip(page * _parPage).take(_parPage).toList();
    return FkPanneau(
      titre: 'Liste du personnel',
      icone: Icons.groups_rounded,
      padding: EdgeInsets.zero,
      action: TextButton.icon(onPressed: _exporterListe, icon: const Icon(Icons.download_rounded, color: Colors.white, size: 18), label: const Text('Exporter', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(builder: (context, b) {
            final recherche = TextField(controller: _q, onChanged: (_) => setState(() => _page = 0), decoration: fkDeco(indice: 'Rechercher un employé, un poste…', icone: Icons.search_rounded));
            final filtre = FkSelect<String>(libelle: '', valeur: _cat, options: ['tous', ..._categories.keys], texte: (v) => v == 'tous' ? 'Toutes les catégories' : (_categories[v] ?? v), onChange: (v) => setState(() {
                  _cat = v;
                  _page = 0;
                }));
            if (b.maxWidth < 520) return Column(children: [recherche, const SizedBox(height: 8), filtre]);
            return Row(children: [Expanded(flex: 3, child: recherche), const SizedBox(width: 10), Expanded(flex: 2, child: filtre)]);
          }),
        ),
        FkTableau(
          colonnes: const ['#', 'Nom & Prénom', 'Poste', 'Catégorie', 'Statut', 'Salaire', 'Actions'],
          poids: const [1, 4, 3, 3, 2, 3, 3],
          largeurMin: 760,
          vide: 'Aucun employé. Clique sur « Nouvel employé » pour commencer.',
          lignes: [
            for (var i = 0; i < vue.length; i++)
              [
                fkCell('${page * _parPage + i + 1}'),
                InkWell(onTap: () => _choisir(vue[i]), child: Text('${'${vue[i]['nom']}'.toUpperCase()} ${vue[i]['prenoms']}', style: TextStyle(fontWeight: FontWeight.w800, color: '${vue[i]['id']}' == '$_selId' ? fkBleuVif : finTexte))),
                fkCell('${vue[i]['poste']}'),
                fkCell(_categories['${vue[i]['categorie']}'] ?? ''),
                vue[i]['statut'] == 'actif' ? FkEtiquette.vert('Actif') : FkEtiquette.gris('Inactif'),
                fkCell(_salaireTexte(vue[i]), gras: true),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(tooltip: 'Voir', visualDensity: VisualDensity.compact, icon: const Icon(Icons.visibility_outlined, color: fkBleuVif), onPressed: () => _choisir(vue[i])),
                  IconButton(tooltip: 'Modifier', visualDensity: VisualDensity.compact, icon: const Icon(Icons.edit_note_rounded, color: fkBleuVif), onPressed: () => _formulaire(vue[i])),
                  IconButton(tooltip: 'Supprimer', visualDensity: VisualDensity.compact, icon: const Icon(Icons.delete_outline_rounded, color: finRouge), onPressed: () => _supprimer(vue[i])),
                ]),
              ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(child: Text('Affichage de ${f.isEmpty ? 0 : page * _parPage + 1} à ${page * _parPage + vue.length} sur ${f.length} employé${f.length > 1 ? 's' : ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_left_rounded), onPressed: page > 0 ? () => setState(() => _page = page - 1) : null),
            Text('${page + 1} / $pages', style: const TextStyle(fontWeight: FontWeight.w800)),
            IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_right_rounded), onPressed: page < pages - 1 ? () => setState(() => _page = page + 1) : null),
          ]),
        ),
      ]),
    );
  }

  // ── Fiche employé ───────────────────────────────────────────
  Widget _panneauFiche() {
    final e = _sel;
    Widget kv(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 110, child: Text('$k :', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
            Expanded(child: Text(v.isEmpty ? '—' : v, style: const TextStyle(fontSize: 13))),
          ]),
        );
    return FkPanneau(
      titre: 'Fiche employé',
      icone: Icons.person_rounded,
      child: e == null
          ? const Padding(padding: EdgeInsets.all(16), child: Text('Choisis un employé dans la liste.', style: TextStyle(color: finGris)))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: const Color(0xFFE3EEFF),
                  child: Text(('${'${e['prenoms']}'.isEmpty ? '' : '${e['prenoms']}'[0]}${'${e['nom']}'.isEmpty ? '' : '${e['nom']}'[0]}').toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: fkMarine)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${'${e['nom']}'.toUpperCase()} ${e['prenoms']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: fkMarine)),
                    const SizedBox(height: 4),
                    e['statut'] == 'actif' ? FkEtiquette.vert('Actif') : FkEtiquette.gris('Inactif'),
                    const SizedBox(height: 4),
                    Text('${e['poste']}${'${e['service']}'.isEmpty ? '' : ' – ${e['service']}'}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  ]),
                ),
              ]),
              const Divider(height: 22),
              kv('Téléphone', '${e['telephone']}'),
              kv('E-mail', '${e['email']}'),
              kv('Matricule', '${e['matricule']}'),
              kv('Recrutement', _jourFr(e['date_recrutement'])),
              kv(e['mode_paiement'] == 'horaire' ? 'Taux horaire' : 'Salaire mensuel', _salaireTexte(e)),
              kv('Catégorie', _categories['${e['categorie']}'] ?? ''),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: () => _formulaire(e), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)), child: const Text('Modifier la fiche')),
            ]),
    );
  }

  // ── Historique des salaires ─────────────────────────────────
  Widget _panneauHistorique() {
    final l = _salaires.take(_toutHistorique ? 36 : 4).toList();
    return FkPanneau(
      titre: 'Historique des salaires',
      icone: Icons.calendar_month_rounded,
      padding: EdgeInsets.zero,
      action: TextButton(onPressed: () => setState(() => _toutHistorique = !_toutHistorique), child: Text(_toutHistorique ? 'Réduire ↑' : 'Voir tout →', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
      child: FkTableau(
        colonnes: const ['Mois', 'Brut', 'Retenues', 'Net à payer', 'Statut'],
        poids: const [3, 3, 3, 3, 3],
        largeurMin: 420,
        vide: 'Aucun salaire calculé pour cet employé.',
        lignes: [
          for (final s in l)
            [
              InkWell(onTap: () => setState(() => _bulletin = s), child: Text(_libMoisCourt('${s['mois']}'), softWrap: false, style: TextStyle(fontWeight: FontWeight.w800, color: identical(_bulletin, s) ? fkBleuVif : finTexte))),
              fkCell(fcfa(s['brut'], unite: false)),
              fkCell(fcfa(s['retenues_total'] ?? s['retenues'], unite: false)),
              fkCell(fcfa(s['net'], unite: false), gras: true),
              s['statut'] == 'paye' ? FkEtiquette.vert('Payé') : FkEtiquette.orange('À verser'),
            ],
        ],
      ),
    );
  }

  // ── Aperçu du bulletin ──────────────────────────────────────
  Widget _panneauBulletin() {
    final e = _sel;
    final s = _bulletin;
    return FkPanneau(
      titre: 'Aperçu du bulletin',
      icone: Icons.description_rounded,
      action: FilledButton.icon(
        onPressed: (e == null || s == null) ? null : _pdfBulletin,
        icon: const Icon(Icons.print_rounded, size: 16),
        label: const Text('Imprimer'),
        style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: fkMarine, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
      ),
      child: (e == null || s == null)
          ? const Padding(padding: EdgeInsets.all(16), child: Text("Aucun bulletin : calcule d'abord les salaires du mois.", style: TextStyle(color: finGris)))
          : _bulletinVue(e, s),
    );
  }

  Widget _bulletinVue(Map<String, dynamic> e, Map<String, dynamic> s) {
    Widget l(String a, String b, {bool gras = false, Color? fond}) => Container(
          color: fond,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(children: [Expanded(child: Text(a, style: TextStyle(fontSize: 12.5, fontWeight: gras ? FontWeight.w800 : FontWeight.w500))), Text(b, style: TextStyle(fontSize: 12.5, fontWeight: gras ? FontWeight.w800 : FontWeight.w500))]),
        );
    final horaire = e['mode_paiement'] == 'horaire';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF94A3B8))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const ScolarHubLogo(size: 34, surFondSombre: false),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            const Text('Bulletin de Salaire', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            Text(_libMois('${s['mois']}'), style: const TextStyle(fontSize: 12.5)),
          ]),
        ]),
        const SizedBox(height: 10),
        Text.rich(TextSpan(children: [const TextSpan(text: 'Employé : ', style: TextStyle(fontWeight: FontWeight.w800)), TextSpan(text: '${e['prenoms']} ${e['nom']}')]), style: const TextStyle(fontSize: 12.5)),
        Text.rich(TextSpan(children: [const TextSpan(text: 'Poste : ', style: TextStyle(fontWeight: FontWeight.w800)), TextSpan(text: '${e['poste']}')]), style: const TextStyle(fontSize: 12.5)),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(border: Border.all(color: fkMarine)),
          child: Column(children: [
            l('Éléments', 'Montant (FCFA)', gras: true, fond: const Color(0xFFE3EEFF)),
            l(horaire ? 'Heures (${s['heures']} h × ${fcfa(e['salaire'], unite: false)})' : 'Salaire de base', fcfa(s['base'], unite: false)),
            l('Primes', fcfa(s['primes'], unite: false)),
            l('Total brut', fcfa(s['brut'], unite: false), gras: true, fond: const Color(0xFFE3EEFF)),
            l('Retenues', fcfa(s['retenues_total'] ?? s['retenues'], unite: false)),
            l('Net à payer', fcfa(s['net'], unite: false), gras: true, fond: const Color(0xFFD9F3E2)),
          ]),
        ),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerLeft, child: s['statut'] == 'paye' ? FkEtiquette.vert('Payé') : FkEtiquette.orange('Calculé · à verser')),
      ]),
    );
  }

  // ── Actions rapides ─────────────────────────────────────────
  Widget _panneauActions() {
    return FkPanneau(
      titre: 'Actions rapides',
      icone: Icons.bolt_rounded,
      child: LayoutBuilder(builder: (context, b) {
        final w = (b.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          SizedBox(width: w, child: FkTuile(icone: Icons.calculate_rounded, libelle: 'Calculer les salaires', onTap: _calculer)),
          SizedBox(width: w, child: FkTuile(icone: Icons.account_balance_wallet_rounded, libelle: 'Verser les salaires', couleur: finVert, onTap: _verser)),
          SizedBox(width: w, child: FkTuile(icone: Icons.print_rounded, libelle: 'État de paie (PDF)', couleur: const Color(0xFF6D4AFF), onTap: _etatDePaie)),
          SizedBox(width: w, child: FkTuile(icone: Icons.table_chart_rounded, libelle: 'Exporter la liste', couleur: finOrange, onTap: _exporterListe)),
        ]);
      }),
    );
  }
}

// ═══ Formulaire employé ═════════════════════════════════════════
class _FormEmploye extends StatefulWidget {
  final Map<String, dynamic>? employe;
  const _FormEmploye({this.employe});
  @override
  State<_FormEmploye> createState() => _FormEmployeState();
}

class _FormEmployeState extends State<_FormEmploye> {
  final _nom = TextEditingController();
  final _prenoms = TextEditingController();
  final _poste = TextEditingController();
  final _service = TextEditingController();
  final _tel = TextEditingController();
  final _email = TextEditingController();
  final _salaire = TextEditingController();
  String _categorie = 'administration';
  String _statut = 'actif';
  DateTime? _recrutement;
  bool _envoi = false;

  static const _postes = {
    'administration': ['Directeur général', 'Directeur adjoint', 'Directeur des études', 'Responsable Finance', 'Comptable', 'Secrétaire', 'Administrateur'],
    'professeur': ['Professeur'],
    'vigile_menagere': ['Vigile', 'Ménagère'],
  };
  static const _services = {'administration': 'Administration', 'professeur': 'Pédagogie', 'vigile_menagere': 'Entretien & sécurité'};

  @override
  void initState() {
    super.initState();
    final e = widget.employe;
    if (e != null) {
      _nom.text = '${e['nom']}';
      _prenoms.text = '${e['prenoms']}';
      _poste.text = '${e['poste']}';
      _service.text = '${e['service']}';
      _tel.text = '${e['telephone']}';
      _email.text = '${e['email']}';
      _salaire.text = '${finNum(e['salaire']).round()}';
      _categorie = '${e['categorie']}';
      _statut = '${e['statut']}';
      _recrutement = DateTime.tryParse('${e['date_recrutement']}');
    } else {
      _service.text = _services[_categorie]!;
    }
  }

  @override
  void dispose() {
    for (final c in [_nom, _prenoms, _poste, _service, _tel, _email, _salaire]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _enregistrer() async {
    if (_nom.text.trim().isEmpty || _poste.text.trim().isEmpty) {
      finMessage(context, 'Le nom et le poste sont obligatoires.', erreur: true);
      return;
    }
    final sal = num.tryParse(_salaire.text.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;
    if (sal <= 0) {
      finMessage(context, _categorie == 'professeur' ? 'Indique le taux horaire.' : 'Indique le salaire mensuel.', erreur: true);
      return;
    }
    setState(() => _envoi = true);
    final corps = {
      'nom': _nom.text.trim(),
      'prenoms': _prenoms.text.trim(),
      'categorie': _categorie,
      'poste': _poste.text.trim(),
      'service': _service.text.trim(),
      'telephone': _tel.text.trim(),
      'email': _email.text.trim(),
      'date_recrutement': _recrutement == null ? null : dateIso(_recrutement!),
      'salaire': sal,
      'statut': _statut,
    };
    final r = widget.employe == null ? await FinanceService.creerEmploye(corps) : await FinanceService.modifierEmploye(widget.employe!['id'], corps);
    if (!mounted) return;
    setState(() => _envoi = false);
    if (r['success'] == true) {
      Navigator.pop(context, true);
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prof = _categorie == 'professeur';
    return AlertDialog(
      title: Text(widget.employe == null ? 'Nouvel employé' : "Modifier l'employé"),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            FkSelect<String>(
              libelle: 'Catégorie',
              requis: true,
              valeur: _categorie,
              options: _categories.keys.toList(),
              texte: (v) => _categories[v] ?? v,
              onChange: (v) => setState(() {
                _categorie = v;
                if (widget.employe == null) _service.text = _services[v]!;
              }),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: FkChamp(libelle: 'Nom', requis: true, controller: _nom)),
              const SizedBox(width: 10),
              Expanded(child: FkChamp(libelle: 'Prénoms', controller: _prenoms)),
            ]),
            const SizedBox(height: 10),
            FkChamp(libelle: 'Poste', requis: true, controller: _poste, indice: 'Ex. Comptable, Vigile…'),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 0, children: [for (final p in _postes[_categorie]!) ActionChip(label: Text(p, style: const TextStyle(fontSize: 12)), visualDensity: VisualDensity.compact, onPressed: () => setState(() => _poste.text = p))]),
            const SizedBox(height: 10),
            FkChamp(libelle: 'Service', controller: _service),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: FkChamp(libelle: 'Téléphone', controller: _tel, type: TextInputType.phone)),
              const SizedBox(width: 10),
              Expanded(child: FkChamp(libelle: 'E-mail', controller: _email, type: TextInputType.emailAddress)),
            ]),
            const SizedBox(height: 10),
            FkChamp(libelle: prof ? 'Taux horaire (FCFA par heure)' : 'Salaire mensuel (FCFA)', requis: true, controller: _salaire, type: TextInputType.number, suffixe: prof ? 'FCFA/h' : 'FCFA'),
            const SizedBox(height: 10),
            const FkLibelle('Date de recrutement'),
            OutlinedButton.icon(
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: _recrutement ?? DateTime.now(), firstDate: DateTime(1990), lastDate: DateTime.now().add(const Duration(days: 366)));
                if (d != null) setState(() => _recrutement = d);
              },
              icon: const Icon(Icons.calendar_today_rounded, size: 16),
              label: Text(_recrutement == null ? 'Choisir une date' : _jourFr(_recrutement!.toIso8601String())),
            ),
            const SizedBox(height: 10),
            FkSelect<String>(libelle: 'Statut', valeur: _statut, options: const ['actif', 'inactif'], texte: (v) => v == 'actif' ? 'Actif' : 'Inactif', onChange: (v) => setState(() => _statut = v)),
            const SizedBox(height: 8),
            FkInfo(prof ? 'Les professeurs sont payés à l\'heure : le salaire du mois = heures effectuées × taux horaire.' : 'Salaire mensuel fixe.'),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _envoi ? null : () => Navigator.pop(context, false), child: const Text('Annuler')),
        FilledButton(onPressed: _envoi ? null : _enregistrer, child: Text(_envoi ? 'Enregistrement…' : 'Enregistrer')),
      ],
    );
  }
}

// ═══ Éditeur : calcul des salaires du mois ══════════════════════
class _EditeurSalaires extends StatefulWidget {
  final String mois;
  const _EditeurSalaires({required this.mois});
  @override
  State<_EditeurSalaires> createState() => _EditeurSalairesState();
}

class _Saisie {
  final Map<String, dynamic> employe;
  final String statut;
  final heures = TextEditingController();
  final absences = TextEditingController();
  final primes = TextEditingController();
  final retenues = TextEditingController();
  late final num avances; // remboursement d'avance retenu automatiquement
  late final num conges; // congé sans solde retenu automatiquement
  _Saisie(this.employe, Map<String, dynamic> l, this.statut) {
    avances = finNum(l['retenue_avances']);
    conges = finNum(l['retenue_conges']);
    String v(dynamic x) {
      final n = finNum(x);
      return n == 0 ? '' : (n == n.roundToDouble() ? '${n.round()}' : '$n');
    }
    heures.text = v(l['heures']);
    absences.text = v(l['jours_absence']);
    primes.text = v(l['primes']);
    retenues.text = v(l['retenues']);
  }
  num _n(TextEditingController c) => num.tryParse(c.text.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;
  bool get horaire => employe['mode_paiement'] == 'horaire';
  num get base => horaire ? (_n(heures) * finNum(employe['salaire'])).round() : finNum(employe['salaire']);
  num get net {
    final v = base + _n(primes) - _n(retenues) - avances - conges;
    return v < 0 ? 0 : v;
  }
  Map<String, dynamic> toJson() => {'personnel_id': employe['id'], 'heures': _n(heures), 'jours_absence': _n(absences).round(), 'primes': _n(primes), 'retenues': _n(retenues)};
  void dispose() {
    for (final c in [heures, absences, primes, retenues]) {
      c.dispose();
    }
  }
}

class _EditeurSalairesState extends State<_EditeurSalaires> {
  List<_Saisie> _l = [];
  bool _charge = true;
  bool _envoi = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    for (final s in _l) {
      s.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    final r = await FinanceService.salairesMois(widget.mois);
    if (!mounted) return;
    if (r['success'] != true) {
      setState(() {
        _charge = false;
        _erreur = '${r['message']}';
      });
      return;
    }
    final l = ((r['lignes'] as List?) ?? const []).map((x) => Map<String, dynamic>.from(x as Map)).toList();
    setState(() {
      _l = [for (final x in l) _Saisie(Map<String, dynamic>.from(x['employe'] as Map), Map<String, dynamic>.from(x['ligne'] as Map), '${x['ligne']['statut'] ?? ''}')];
      _charge = false;
    });
  }

  Future<void> _enregistrer() async {
    final modifiables = _l.where((s) => s.statut != 'paye').toList();
    if (modifiables.isEmpty) {
      Navigator.pop(context, false);
      return;
    }
    setState(() => _envoi = true);
    final r = await FinanceService.enregistrerSalaires(widget.mois, [for (final s in modifiables) s.toJson()]);
    if (!mounted) return;
    setState(() => _envoi = false);
    if (r['success'] == true) {
      finMessage(context, '${r['enregistres']} salaire(s) calculé(s).');
      Navigator.pop(context, true);
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Widget _champ(TextEditingController c, String indice, bool actif) => SizedBox(
        width: 92,
        child: TextField(controller: c, enabled: actif, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: fkDeco(indice: indice, grise: !actif)),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Calculer les salaires — ${_libMois(widget.mois)}'),
      content: SizedBox(
        width: 860,
        height: 460,
        child: _charge
            ? const Center(child: CircularProgressIndicator())
            : _erreur != null
                ? Center(child: Text(_erreur!, style: const TextStyle(color: finRouge)))
                : _l.isEmpty
                    ? const Center(child: Text('Aucun employé actif. Ajoute d\'abord du personnel.'))
                    : Column(children: [
                        const FkInfo('Professeurs : saisis les heures effectuées. Pour les autres, le salaire mensuel est fixe. « Retenues » : montant libre (absences…). La colonne « auto » ajoute toute seule les remboursements d\'avances et les congés sans solde.'),
                        const SizedBox(height: 8),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: 930,
                              child: ListView(children: [
                                for (final s in _l)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 4),
                                    child: Row(children: [
                                      SizedBox(
                                        width: 190,
                                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                          Text('${s.employe['prenoms']} ${s.employe['nom']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13), overflow: TextOverflow.ellipsis),
                                          Text(s.horaire ? '${s.employe['poste']} · ${fcfa(s.employe['salaire'], unite: false)} FCFA/h' : '${s.employe['poste']} · ${fcfa(s.employe['salaire'], unite: false)}', style: const TextStyle(fontSize: 11.5, color: finGris), overflow: TextOverflow.ellipsis),
                                        ]),
                                      ),
                                      _champ(s.heures, s.horaire ? 'Heures' : '—', s.horaire && s.statut != 'paye'),
                                      const SizedBox(width: 6),
                                      _champ(s.absences, 'Abs. (j)', s.statut != 'paye'),
                                      const SizedBox(width: 6),
                                      _champ(s.primes, 'Primes', s.statut != 'paye'),
                                      const SizedBox(width: 6),
                                      _champ(s.retenues, 'Retenues', s.statut != 'paye'),
                                      const SizedBox(width: 6),
                                      SizedBox(
                                        width: 104,
                                        child: (s.avances + s.conges) > 0
                                            ? Tooltip(
                                                message: [if (s.avances > 0) 'Avance : ${fcfa(s.avances)}', if (s.conges > 0) 'Congé sans solde : ${fcfa(s.conges)}'].join('\n'),
                                                child: Text('− ${fcfa(s.avances + s.conges, unite: false)} auto', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: finOrange)),
                                              )
                                            : const Text('—', style: TextStyle(color: finGris)),
                                      ),
                                      const SizedBox(width: 6),
                                      SizedBox(
                                        width: 110,
                                        child: s.statut == 'paye'
                                            ? FkEtiquette.vert('Payé')
                                            : Text(fcfa(s.net), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w900, color: fkMarine)),
                                      ),
                                    ]),
                                  ),
                              ]),
                            ),
                          ),
                        ),
                      ]),
      ),
      actions: [
        TextButton(onPressed: _envoi ? null : () => Navigator.pop(context, false), child: const Text('Annuler')),
        FilledButton(onPressed: (_envoi || _charge) ? null : _enregistrer, child: Text(_envoi ? 'Enregistrement…' : 'Enregistrer les salaires')),
      ],
    );
  }
}
