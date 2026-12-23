// lib/admin/finance_vue_page.dart
// Vue d'ensemble : tableau de bord financier (d'après la maquette).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';
import 'admin_finances_etudiants.dart';

class FinanceVuePage extends StatefulWidget {
  final String? annee;
  /// Pour aller vers une autre page du menu (clé : 'encaissements', 'impayes', 'journal'…).
  final void Function(String cle)? onAller;
  const FinanceVuePage({super.key, required this.annee, this.onAller});
  @override
  State<FinanceVuePage> createState() => _FinanceVuePageState();
}

class _FinanceVuePageState extends State<FinanceVuePage> {
  Map<String, dynamic>? _rap;
  List<Map<String, dynamic>> _etudiants = [];
  List<Map<String, dynamic>> _paiements = [];
  bool _charge = true;
  String? _erreur;
  String _periode = '6'; // '6' | '12' | 'annee'

  static const _moisCourts = ['Janv', 'Févr', 'Mars', 'Avr', 'Mai', 'Juin', 'Juil', 'Août', 'Sept', 'Oct', 'Nov', 'Déc'];

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  List<Map<String, dynamic>> _liste(dynamic v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _recharger() async {
    final res = await Future.wait([
      FinanceService.rapport(widget.annee),
      FinanceService.etudiants(annee: widget.annee),
      FinanceService.versements(),
    ]);
    if (!mounted) return;
    setState(() {
      _charge = false;
      if (res[0]['success'] == true) {
        _rap = res[0];
        _erreur = null;
      } else {
        _erreur = '${res[0]['message']}';
      }
      if (res[1]['success'] == true) _etudiants = _liste(res[1]['data']);
      if (res[2]['success'] == true) _paiements = _liste(res[2]['data']);
    });
  }

  // ── Utilitaires ─────────────────────────────────────────────
  String _court(num v) {
    String f(num x, int d) => x.toStringAsFixed(d).replaceAll('.', ',');
    if (v >= 1000000) return '${f(v / 1000000, v % 1000000 == 0 ? 0 : 2)} M';
    if (v >= 1000) return '${f(v / 1000, 0)} k';
    return f(v, 0);
  }

  String _dateHeure(dynamic v) {
    final d = DateTime.tryParse('$v')?.toLocal();
    if (d == null) return '';
    String d2(int n) => n.toString().padLeft(2, '0');
    return '${d2(d.day)}/${d2(d.month)}/${d.year} ${d2(d.hour)}:${d2(d.minute)}';
  }

  int? _jours(Map<String, dynamic> e) {
    final d = DateTime.tryParse('${e['en_retard_depuis'] ?? ''}');
    if (d == null) return null;
    final n = DateTime.now().difference(d).inDays;
    return n < 0 ? 0 : n;
  }

  void _exporter() {
    final k = Map<String, dynamic>.from(_rap!['kpis'] as Map);
    final b = StringBuffer('Indicateur;Valeur\n');
    b.writeln('Montant attendu;${finNum(k['attendu']).round()}');
    b.writeln('Montant encaissé;${finNum(k['encaisse']).round()}');
    b.writeln('Reste à recouvrer;${finNum(k['reste']).round()}');
    b.writeln('Taux de recouvrement (%);${k['taux']}');
    b.writeln('Étudiants en retard;${k['nb_en_retard']}');
    b.writeln('\nMois;Encaissements;Prévisions;Dépenses');
    for (final m in _liste(_rap!['mensuel'])) {
      b.writeln('${m['mois']};${finNum(m['recettes']).round()};${finNum(m['previsions']).round()};${finNum(m['depenses']).round()}');
    }
    Clipboard.setData(ClipboardData(text: b.toString()));
    finMessage(context, 'Tableau de bord copié. Colle-le dans Excel.');
  }

  // ═══ Interface ═══════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    if (_charge) return const Center(child: CircularProgressIndicator());
    if (_rap == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_erreur ?? 'Erreur', style: const TextStyle(color: finRouge)),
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
        final large = c.maxWidth >= 1000;
        final evolution = _panneauEvolution();
        final moyens = _panneauMoyens();
        final echeances = _panneauEcheances();
        final derniers = _panneauDerniers();
        final info = _panneauInfo();
        return RefreshIndicator(
          onRefresh: _recharger,
          child: ListView(padding: EdgeInsets.all(c.maxWidth < 700 ? 12 : 22), children: [
            FkEntete(
              icone: Icons.insert_chart_rounded,
              titre: 'Tableau de bord financier',
              sousTitre: 'Suivez la situation financière de votre établissement. Année ${widget.annee ?? ''}.',
              libelleBouton: FinDroits.peut('encaisser') ? 'Nouvel encaissement' : null,
              iconeBouton: Icons.credit_card_rounded,
              onBouton: () => widget.onAller?.call('encaissements'),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: _exporter,
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Exporter'),
                style: OutlinedButton.styleFrom(foregroundColor: fkBleuVif, side: const BorderSide(color: fkBleuVif), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14)),
              ),
            ),
            const SizedBox(height: 12),
            _kpis(),
            const SizedBox(height: 16),
            if (large)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: evolution),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: moyens),
              ])
            else ...[evolution, const SizedBox(height: 14), moyens],
            const SizedBox(height: 16),
            if (large)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(children: [echeances, const SizedBox(height: 16), derniers])),
                const SizedBox(width: 16),
                SizedBox(width: 300, child: info),
              ])
            else ...[echeances, const SizedBox(height: 14), derniers, const SizedBox(height: 14), info],
          ]),
        );
      }),
    );
  }

  Widget _kpis() {
    final k = Map<String, dynamic>.from(_rap!['kpis'] as Map);
    final taux = finNum(k['taux']).toDouble();
    final inscrits = finNum(k['nb_inscrits']) > 0 ? finNum(k['nb_inscrits']) : _etudiants.length;
    final pct = inscrits > 0 ? finNum(k['nb_en_retard']) / inscrits * 100 : 0;
    return FkRangeeKpi(cartes: [
      FkKpi(icone: Icons.savings_rounded, couleur: fkBleuVif, fond: const Color(0xFFE3EEFF), titre: 'Montant encaissé', valeur: fcfa(k['encaisse']), note: 'Sur ${fcfa(k['attendu'])} attendus'),
      FkKpi(icone: Icons.schedule_rounded, couleur: finOrange, fond: const Color(0xFFFFEBC9), titre: 'Reste à recouvrer', valeur: fcfa(k['reste']), note: '${k['nb_impayes']} étudiant(s) avec un solde'),
      FkKpi(icone: Icons.check_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: 'Taux de recouvrement', valeur: '${taux.toStringAsFixed(1).replaceAll('.', ',')} %', note: 'Encaissé / attendu', progression: (taux / 100).clamp(0.0, 1.0)),
      FkKpi(icone: Icons.groups_rounded, couleur: const Color(0xFF6D4AFF), fond: const Color(0xFFEDE6FF), titre: 'Étudiants en retard', valeur: '${k['nb_en_retard']}', note: '≈ ${pct.toStringAsFixed(1).replaceAll('.', ',')} % des inscrits'),
    ]);
  }

  // ── Évolution des encaissements ─────────────────────────────
  Widget _panneauEvolution() {
    var mensuel = _liste(_rap!['mensuel']);
    final now = DateTime.now();
    final cle = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    var fin = mensuel.indexWhere((m) => m['mois'] == cle);
    if (fin < 0) fin = mensuel.length - 1;
    var donnees = mensuel;
    if (_periode == '6') {
      final debut = (fin - 5).clamp(0, mensuel.length - 1);
      donnees = mensuel.sublist(debut, fin + 1);
    } else if (_periode == 'annee') {
      num e = 0, p = 0;
      donnees = [
        for (final m in mensuel)
          {'mois': m['mois'], 'recettes': e += finNum(m['recettes']), 'previsions': p += finNum(m['previsions'])}
      ];
    }
    Widget onglet(String v, String t) => InkWell(
          onTap: () => setState(() => _periode = v),
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: _periode == v ? fkBleuVif : Colors.transparent, borderRadius: BorderRadius.circular(18)),
            child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _periode == v ? Colors.white : Colors.white70)),
          ),
        );
    return FkPanneau(
      titre: 'Évolution des encaissements',
      icone: Icons.bar_chart_rounded,
      action: Row(mainAxisSize: MainAxisSize.min, children: [onglet('6', '6 mois'), onglet('12', '12 mois'), onglet('annee', 'Cumulé')]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _legende(fkBleuVif, 'Encaissements'),
          const SizedBox(width: 18),
          _legende(const Color(0xFFF5B800), 'Prévisions (échéances)'),
        ]),
        const SizedBox(height: 12),
        _Barres(donnees: donnees, moisCourts: _moisCourts, court: _court),
      ]),
    );
  }

  Widget _legende(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(t, style: const TextStyle(fontSize: 12, color: finTexte)),
      ]);

  // ── Paiements par moyen ─────────────────────────────────────
  Color _couleurMode(String m, int i) {
    const fixes = {'orange_money': Color(0xFF1D4ED8), 'moov_money': Color(0xFFF5B800), 'especes': Color(0xFF16A34A), 'virement': Color(0xFF7C3AED)};
    const autres = [Color(0xFFF97316), Color(0xFF0EA5E9), Color(0xFFEC4899), Color(0xFF64748B)];
    return fixes[m] ?? autres[i % autres.length];
  }

  Widget _panneauMoyens() {
    final modes = _liste(_rap!['par_mode']);
    final total = modes.fold<num>(0, (s, m) => s + finNum(m['total']));
    return FkPanneau(
      titre: 'Paiements par moyen',
      icone: Icons.pie_chart_rounded,
      child: total <= 0
          ? const Padding(padding: EdgeInsets.all(20), child: Text('Aucun paiement enregistré.', style: TextStyle(color: finGris)))
          : LayoutBuilder(builder: (context, c) {
              final anneau = FkAnneau(
                taille: 150,
                valeurs: [for (final m in modes) finNum(m['total']).toDouble()],
                couleurs: [for (var i = 0; i < modes.length; i++) _couleurMode('${modes[i]['mode']}', i)],
                centre: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_court(total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: fkMarine)),
                  const Text('FCFA', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fkMarine)),
                ]),
              );
              final legende = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = 0; i < modes.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: _couleurMode('${modes[i]['mode']}', i), shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${modes[i]['label']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          Text('${(finNum(modes[i]['total']) / total * 100).toStringAsFixed(1).replaceAll('.', ',')} %', style: const TextStyle(fontSize: 12, color: finGris)),
                        ]),
                      ),
                    ]),
                  ),
              ]);
              if (c.maxWidth < 330) return Column(children: [anneau, const SizedBox(height: 12), legende]);
              return Row(children: [anneau, const SizedBox(width: 16), Expanded(child: legende)]);
            }),
    );
  }

  // ── Échéances à surveiller ──────────────────────────────────
  Widget _avatar(Map<String, dynamic> e) {
    final url = '${e['photo_carte_url'] ?? ''}';
    final ini = '${'${e['nom'] ?? ' '}'.trim().isEmpty ? '?' : '${e['nom']}'.trim()[0]}${'${e['prenoms'] ?? ''}'.trim().isEmpty ? '' : '${e['prenoms']}'.trim()[0]}'.toUpperCase();
    return CircleAvatar(
      radius: 15,
      backgroundColor: const Color(0xFFDCE7F7),
      backgroundImage: url.isEmpty ? null : NetworkImage(url),
      onBackgroundImageError: url.isEmpty ? null : (_, __) {},
      child: url.isEmpty ? Text(ini, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: fkMarine)) : null,
    );
  }

  Widget _panneauEcheances() {
    final l = _etudiants.where((e) => finNum(e['reste']) > 0 && finNum(e['montant_en_retard']) > 0).toList()
      ..sort((a, b) {
        final c = (_jours(b) ?? -1).compareTo(_jours(a) ?? -1);
        return c != 0 ? c : finNum(b['montant_en_retard']).compareTo(finNum(a['montant_en_retard']));
      });
    final vue = l.take(3).toList();
    return FkPanneau(
      titre: 'Échéances à surveiller',
      icone: Icons.notifications_active_rounded,
      padding: EdgeInsets.zero,
      action: TextButton(
        onPressed: FinDroits.peut('relances') ? () => widget.onAller?.call('impayes') : null,
        child: const Text('Voir tous les impayés →', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      child: FkTableau(
        colonnes: const ['Étudiant', 'Filière / Niveau', 'Tranche due', 'Montant dû', 'Statut', 'Action'],
        poids: const [4, 4, 2, 3, 2, 3],
        largeurMin: 700,
        vide: 'Aucune échéance en retard.',
        lignes: [
          for (final e in vue)
            [
              Row(children: [
                _avatar(e),
                const SizedBox(width: 8),
                Expanded(child: fkCell('${'${e['nom'] ?? ''}'.toUpperCase()} ${e['prenoms'] ?? ''}', gras: true)),
              ]),
              fkCell('${e['filiere_nom'] ?? ''} / ${e['niveau'] ?? ''}'),
              fkCell('${e['tranche_due'] == null ? '—' : 'Tranche ${e['tranche_due']}'}'),
              fkCell(fcfa(e['montant_en_retard']), gras: true),
              FkEtiquette.rouge('En retard'),
              OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => FicheFinanceEtudiant(etudiantId: e['id'], annee: widget.annee)));
                  _recharger();
                },
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: const Text('Voir le compte', style: TextStyle(fontSize: 12)),
                style: OutlinedButton.styleFrom(foregroundColor: fkBleuVif, side: const BorderSide(color: fkBleuVif), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8)),
              ),
            ],
        ],
      ),
    );
  }

  // ── Derniers paiements reçus ────────────────────────────────
  Widget _panneauDerniers() {
    final vue = _paiements.take(4).toList();
    return FkPanneau(
      titre: 'Derniers paiements reçus',
      icone: Icons.receipt_long_rounded,
      padding: EdgeInsets.zero,
      action: TextButton(
        onPressed: FinDroits.peut('journal') ? () => widget.onAller?.call('journal') : null,
        child: const Text("Voir tout l'historique →", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      child: FkTableau(
        colonnes: const ['Date', 'Étudiant', 'Filière / Niveau', 'N° reçu', 'Mode de paiement', 'Montant', 'Reçu'],
        poids: const [3, 4, 4, 3, 3, 3, 1],
        largeurMin: 760,
        vide: 'Aucun paiement enregistré.',
        lignes: [
          for (final v in vue)
            [
              fkCell(_dateHeure(v['date'])),
              fkCell('${'${v['nom'] ?? ''}'.toUpperCase()} ${v['prenoms'] ?? ''}', gras: true),
              fkCell('${v['filiere_nom'] ?? ''} / ${v['niveau'] ?? ''}'),
              fkCell('${v['numero_recu'] ?? '—'}'),
              fkCell(kModes['${v['mode']}'] ?? '${v['mode']}'),
              fkCell(fcfa(v['montant']), gras: true),
              IconButton(
                tooltip: 'Reçu',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.download_rounded, color: fkBleuVif),
                onPressed: () => ouvrirRecu(context, v['id']),
              ),
            ],
        ],
      ),
    );
  }

  // ── Information importante ──────────────────────────────────
  Widget _panneauInfo() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFEAF2FF), Color(0xFFD3E4FB)]),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fkBordure),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.campaign_rounded, color: fkMarine),
          SizedBox(width: 8),
          Expanded(child: Text('Information importante', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: fkMarine))),
        ]),
        const SizedBox(height: 10),
        const Text(
          "Configurez les rappels automatiques (étudiants et parents) et les restrictions d'accès aux notes en cas d'impayé.",
          style: TextStyle(fontSize: 13, color: finTexte, height: 1.4),
        ),
        const SizedBox(height: 14),
        Center(
          child: FilledButton.icon(
            onPressed: () => finMessage(context, 'La page « Paramètres financiers » arrive bientôt.'),
            icon: const Icon(Icons.settings_rounded, size: 18),
            label: const Text('Aller aux paramètres'),
            style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
          ),
        ),
        const SizedBox(height: 14),
        const Center(child: Icon(Icons.fact_check_rounded, size: 70, color: Color(0xFF9DBBE6))),
      ]),
    );
  }
}

/// Diagramme en barres : encaissements (bleu) et prévisions (jaune), par mois.
class _Barres extends StatelessWidget {
  final List<Map<String, dynamic>> donnees;
  final List<String> moisCourts;
  final String Function(num) court;
  const _Barres({required this.donnees, required this.moisCourts, required this.court});

  num _plafond(num max) {
    if (max <= 0) return 1000;
    var pas = 1.0;
    while (pas * 10 < max) {
      pas *= 10;
    }
    for (final m in [1, 2, 2.5, 5, 10]) {
      if (pas * m >= max) return pas * m;
    }
    return pas * 10;
  }

  @override
  Widget build(BuildContext context) {
    num max = 0;
    for (final m in donnees) {
      final a = finNum(m['recettes']);
      final b = finNum(m['previsions']);
      if (a > max) max = a;
      if (b > max) max = b;
    }
    final haut = _plafond(max);
    const h = 170.0;
    String libelle(dynamic k) {
      final p = '$k'.split('-');
      final i = p.length == 2 ? (int.tryParse(p[1]) ?? 1) - 1 : 0;
      return moisCourts[i.clamp(0, 11)];
    }

    Widget barre(num v, Color c) => Container(
          width: 16,
          height: (v / haut * h).toDouble().clamp(0.0, h),
          decoration: BoxDecoration(color: c, borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
        );
    return Column(children: [
      SizedBox(
        height: h,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 44,
            child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 4; i >= 0; i--) Text(i == 0 ? '0' : court(haut * i / 4), style: const TextStyle(fontSize: 10.5, color: finGris)),
            ]),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Stack(children: [
              Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                for (var i = 0; i < 5; i++) Container(height: 1, color: const Color(0xFFE3EAF4)),
              ]),
              Positioned.fill(child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                for (final m in donnees)
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Tooltip(message: 'Encaissé : ${fcfa(m['recettes'])}', child: barre(finNum(m['recettes']), fkBleuVif)),
                    const SizedBox(width: 3),
                    Tooltip(message: 'Prévu : ${fcfa(m['previsions'])}', child: barre(finNum(m['previsions']), const Color(0xFFF5B800))),
                  ]),
              ])),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 6),
      Row(children: [
        const SizedBox(width: 50),
        Expanded(
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            for (final m in donnees) Text(libelle(m['mois']), style: const TextStyle(fontSize: 11.5, color: finTexte)),
          ]),
        ),
      ]),
    ]);
  }
}
