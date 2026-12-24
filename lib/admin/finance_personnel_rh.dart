// lib/admin/finance_personnel_rh.dart
// Personnel : onglets « Avances », « Congés » et « Évaluations » (affichés dans la page Personnel & Salaires).
//  - Avance : somme versée à l'employé, remboursée par retenue automatique sur les salaires suivants.
//  - Congé : payé / maladie (sans effet sur le salaire) ou sans solde (retenue = salaire ÷ 30 × jours).
//  - Évaluation : cinq critères notés sur 20 ; la moyenne et l'appréciation sont calculées.
import 'package:flutter/material.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/finance_service.dart';

String _jour(dynamic iso) {
  final d = DateTime.tryParse('$iso');
  if (d == null) return '—';
  String d2(int n) => n.toString().padLeft(2, '0');
  return '${d2(d.day)}/${d2(d.month)}/${d.year}';
}

const _moisNoms = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];
String _libMois(String m) {
  final p = m.split('-');
  if (p.length != 2) return m;
  final i = int.tryParse(p[1]) ?? 1;
  return '${_moisNoms[(i - 1).clamp(0, 11).toInt()]} ${p[0]}';
}

List<Map<String, dynamic>> _liste(dynamic v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
String _nomEmp(Map<String, dynamic> e) => '${e['prenoms'] ?? ''} ${e['nom'] ?? ''}'.trim();

Future<String?> _choisirDate(BuildContext context, String? initiale, {DateTime? min, DateTime? max}) async {
  final base = DateTime.tryParse(initiale ?? '') ?? DateTime.now();
  final d = await showDatePicker(
    context: context,
    initialDate: base,
    firstDate: min ?? DateTime(2020),
    lastDate: max ?? DateTime(2100),
  );
  return d == null ? null : dateIso(d);
}

Widget _champDate(BuildContext context, String libelle, String? valeur, ValueChanged<String> onChoix, {bool requis = true}) {
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    FkLibelle(libelle, requis: requis),
    InkWell(
      onTap: () async {
        final v = await _choisirDate(context, valeur);
        if (v != null) onChoix(v);
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
        child: Row(children: [
          const Icon(Icons.calendar_today_rounded, size: 18, color: fkBleuVif),
          const SizedBox(width: 8),
          Text(valeur == null ? 'Choisir une date' : _jour(valeur), style: TextStyle(fontWeight: FontWeight.w600, color: valeur == null ? finGris : finTexte)),
        ]),
      ),
    ),
  ]);
}

Widget _erreurEtRecharger(String? erreur, VoidCallback recharger) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(erreur ?? 'Erreur.', textAlign: TextAlign.center, style: const TextStyle(color: finRouge)),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: recharger, child: const Text('Réessayer')),
        ]),
      ),
    );

Widget _boutonAjout(String texte, VoidCallback onTap) => FilledButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.add_rounded, size: 18),
      label: Text(texte, style: const TextStyle(fontWeight: FontWeight.w800)),
      style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: fkMarine, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
    );

// ═══ AVANCES ═══════════════════════════════════════════════════════════════
class PersonnelAvancesTab extends StatefulWidget {
  final List<Map<String, dynamic>> employes;
  const PersonnelAvancesTab({super.key, required this.employes});
  @override
  State<PersonnelAvancesTab> createState() => _PersonnelAvancesTabState();
}

class _PersonnelAvancesTabState extends State<PersonnelAvancesTab> {
  List<Map<String, dynamic>> _data = [];
  Map<String, dynamic> _resume = {};
  bool _charge = true;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  Future<void> _recharger() async {
    final r = await FinanceService.avances();
    if (!mounted) return;
    setState(() {
      _charge = false;
      if (r['success'] == true) {
        _erreur = null;
        _data = _liste(r['data']);
        _resume = Map<String, dynamic>.from((r['resume'] as Map?) ?? {});
      } else {
        _erreur = '${r['message']}';
      }
    });
  }

  List<Map<String, dynamic>> get _actifs => widget.employes.where((e) => e['statut'] != 'inactif').toList();

  Future<void> _nouvelle() async {
    if (_actifs.isEmpty) {
      finMessage(context, "Aucun employé actif. Ajoute d'abord du personnel.", erreur: true);
      return;
    }
    Map<String, dynamic>? emp;
    final montant = TextEditingController();
    final motif = TextEditingController();
    var mens = 1;
    var mode = 'especes';
    final now = DateTime.now();
    final mois = [for (var i = 1; i <= 6; i++) () {
          final d = DateTime(now.year, now.month + i, 1);
          return '${d.year}-${d.month.toString().padLeft(2, '0')}';
        }()];
    var premier = mois.first;
    var envoi = false;
    final ok = await finFeuille<bool>(context, titre: 'Nouvelle avance sur salaire', contenu: (c) {
      return StatefulBuilder(builder: (c, setS) {
        final m = num.tryParse(montant.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FkSelect<Map<String, dynamic>>(libelle: 'Employé', requis: true, valeur: emp, options: _actifs, icone: Icons.person_rounded, texte: _nomEmp, onChange: (v) => setS(() => emp = v)),
          const SizedBox(height: 10),
          FkChamp(libelle: 'Montant de l\'avance', requis: true, controller: montant, type: TextInputType.number, suffixe: 'FCFA', onChanged: (_) => setS(() {})),
          const SizedBox(height: 10),
          FkSelect<int>(libelle: 'Remboursement', valeur: mens, options: const [1, 2, 3, 4, 5, 6, 9, 12], texte: (v) => v == 1 ? 'En une fois' : 'En $v mensualités', onChange: (v) => setS(() => mens = v)),
          const SizedBox(height: 10),
          FkSelect<String>(libelle: 'Première retenue sur le salaire de', valeur: premier, options: mois, texte: _libMois, onChange: (v) => setS(() => premier = v)),
          const SizedBox(height: 10),
          FkSelect<String>(libelle: 'Mode de versement', valeur: mode, options: const ['especes', 'virement', 'orange_money', 'moov_money', 'wave', 'cheque'], texte: (v) => kModes[v] ?? v, onChange: (v) => setS(() => mode = v)),
          const SizedBox(height: 10),
          FkChamp(libelle: 'Motif (optionnel)', controller: motif, indice: 'Ex. frais médicaux'),
          if (m > 0) ...[
            const SizedBox(height: 10),
            FkInfo('Retenue : ${fcfa((m / mens).ceil())} par mois pendant $mens mois, à partir de ${_libMois(premier)}. L\'avance est enregistrée comme dépense « salaires ».'),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: envoi
                ? null
                : () async {
                    if (emp == null || m <= 0) {
                      finMessage(c, "Choisis l'employé et saisis un montant.", erreur: true);
                      return;
                    }
                    setS(() => envoi = true);
                    final r = await FinanceService.creerAvance({'personnel_id': emp!['id'], 'montant': m, 'mensualites': mens, 'premier_mois': premier, 'mode': mode, 'motif': motif.text.trim()});
                    if (!c.mounted) return;
                    if (r['success'] == true) {
                      Navigator.pop(c, true);
                    } else {
                      setS(() => envoi = false);
                      finMessage(c, '${r['message']}', erreur: true);
                    }
                  },
            style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(vertical: 15)),
            child: Text(envoi ? 'Enregistrement…' : "Enregistrer l'avance", style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]);
      });
    });
    montant.dispose();
    motif.dispose();
    if (ok == true) {
      if (mounted) finMessage(context, 'Avance enregistrée.');
      await _recharger();
    }
  }

  Future<void> _annuler(Map<String, dynamic> a) async {
    final oui = await finConfirmer(context, 'Annuler cette avance ?', "L'avance de ${fcfa(a['montant'])} à ${a['nom']} sera annulée et la dépense correspondante supprimée.", oui: 'Annuler l\'avance', danger: true);
    if (oui != true) return;
    final r = await FinanceService.annulerAvance(a['id']);
    if (!mounted) return;
    if (r['success'] == true) {
      finMessage(context, 'Avance annulée.');
      await _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_charge) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
    if (_erreur != null) return _erreurEtRecharger(_erreur, () {
          setState(() => _charge = true);
          _recharger();
        });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FkRangeeKpi(cartes: [
        FkKpi(icone: Icons.request_quote_rounded, couleur: fkBleuVif, fond: const Color(0xFFE3EEFF), titre: 'Avances en cours', valeur: '${_resume['en_cours'] ?? 0}', note: 'À rembourser'),
        FkKpi(icone: Icons.hourglass_bottom_rounded, couleur: finOrange, fond: const Color(0xFFFFEFD6), titre: 'Reste à rembourser', valeur: fcfa(_resume['reste_total'] ?? 0), note: 'Retenu sur les salaires'),
        FkKpi(icone: Icons.payments_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: 'Total accordé', valeur: fcfa(_resume['accorde_total'] ?? 0), note: 'Hors avances annulées'),
      ]),
      const SizedBox(height: 14),
      FkPanneau(
        titre: 'Avances sur salaire',
        icone: Icons.request_quote_rounded,
        padding: EdgeInsets.zero,
        action: _boutonAjout('Nouvelle avance', _nouvelle),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FkTableau(
            colonnes: const ['Employé', 'Date', 'Montant', 'Mensualité', '1re retenue', 'Remboursé', 'Reste', 'Statut', 'Action'],
            poids: const [4, 3, 3, 3, 3, 3, 3, 3, 2],
            largeurMin: 900,
            vide: 'Aucune avance enregistrée.',
            lignes: [
              for (final a in _data)
                [
                  fkCell('${a['nom']}', gras: true),
                  fkCell(_jour(a['date_avance'])),
                  fkCell(fcfa(a['montant'], unite: false), gras: true),
                  fkCell('${fcfa(a['mensualite'], unite: false)} × ${a['mensualites']}'),
                  fkCell(_libMois('${a['premier_mois']}')),
                  fkCell(fcfa(a['rembourse'], unite: false)),
                  fkCell(fcfa(a['reste'], unite: false), gras: true),
                  a['statut'] == 'solde' ? FkEtiquette.vert('Soldée') : a['statut'] == 'annule' ? FkEtiquette.gris('Annulée') : FkEtiquette.orange('En cours'),
                  (a['statut'] == 'en_cours' && finNum(a['rembourse']) == 0)
                      ? IconButton(tooltip: 'Annuler', onPressed: () => _annuler(a), icon: const Icon(Icons.cancel_outlined, color: finRouge, size: 20))
                      : const SizedBox.shrink(),
                ],
            ],
          ),
          const Padding(
            padding: EdgeInsets.all(12),
            child: FkInfo("Chaque mensualité est retenue automatiquement quand tu calcules les salaires, et comptée comme remboursée quand les salaires sont versés. Une avance déjà remboursée en partie ne peut plus être annulée."),
          ),
        ]),
      ),
    ]);
  }
}

// ═══ CONGÉS ════════════════════════════════════════════════════════════════
const _typesConge = {'paye': 'Congé payé', 'maladie': 'Maladie', 'sans_solde': 'Sans solde'};

class PersonnelCongesTab extends StatefulWidget {
  final List<Map<String, dynamic>> employes;
  const PersonnelCongesTab({super.key, required this.employes});
  @override
  State<PersonnelCongesTab> createState() => _PersonnelCongesTabState();
}

class _PersonnelCongesTabState extends State<PersonnelCongesTab> {
  List<Map<String, dynamic>> _data = [];
  Map<String, dynamic> _soldes = {};
  Map<String, dynamic> _resume = {};
  String _annee = '';
  bool _charge = true;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  Future<void> _recharger() async {
    final r = await FinanceService.conges();
    if (!mounted) return;
    setState(() {
      _charge = false;
      if (r['success'] == true) {
        _erreur = null;
        _data = _liste(r['data']);
        _soldes = Map<String, dynamic>.from((r['soldes'] as Map?) ?? {});
        _resume = Map<String, dynamic>.from((r['resume'] as Map?) ?? {});
        _annee = '${r['annee'] ?? ''}';
      } else {
        _erreur = '${r['message']}';
      }
    });
  }

  List<Map<String, dynamic>> get _actifs => widget.employes.where((e) => e['statut'] != 'inactif').toList();

  Future<void> _nouveau() async {
    if (_actifs.isEmpty) {
      finMessage(context, "Aucun employé actif. Ajoute d'abord du personnel.", erreur: true);
      return;
    }
    Map<String, dynamic>? emp;
    var type = 'paye';
    String? debut;
    String? fin;
    final motif = TextEditingController();
    var envoi = false;
    String? retenueInfo;
    final ok = await finFeuille<bool>(context, titre: 'Nouveau congé', contenu: (c) {
      return StatefulBuilder(builder: (c, setS) {
        final d1 = DateTime.tryParse(debut ?? '');
        final d2 = DateTime.tryParse(fin ?? '');
        final jours = (d1 != null && d2 != null && !d2.isBefore(d1)) ? d2.difference(d1).inDays + 1 : 0;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FkSelect<Map<String, dynamic>>(libelle: 'Employé', requis: true, valeur: emp, options: _actifs, icone: Icons.person_rounded, texte: _nomEmp, onChange: (v) => setS(() => emp = v)),
          const SizedBox(height: 10),
          FkSelect<String>(libelle: 'Type de congé', valeur: type, options: _typesConge.keys.toList(), texte: (v) => _typesConge[v] ?? v, onChange: (v) => setS(() => type = v)),
          const SizedBox(height: 10),
          _champDate(c, 'Du', debut, (v) => setS(() {
                debut = v;
                if (fin == null || fin!.compareTo(v) < 0) fin = v;
              })),
          const SizedBox(height: 10),
          _champDate(c, 'Au (inclus)', fin, (v) => setS(() => fin = v)),
          const SizedBox(height: 10),
          FkChamp(libelle: 'Motif (optionnel)', controller: motif, indice: 'Ex. congé annuel'),
          if (jours > 0) ...[
            const SizedBox(height: 10),
            FkInfo(type == 'sans_solde'
                ? '$jours jour${jours > 1 ? 's' : ''} sans solde : une retenue de salaire (salaire ÷ 30 × jours) sera appliquée au calcul des salaires.'
                : '$jours jour${jours > 1 ? 's' : ''} — le salaire n\'est pas modifié.'),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: envoi
                ? null
                : () async {
                    if (emp == null || debut == null || fin == null) {
                      finMessage(c, "Choisis l'employé et les dates.", erreur: true);
                      return;
                    }
                    setS(() => envoi = true);
                    final r = await FinanceService.creerConge({'personnel_id': emp!['id'], 'type': type, 'date_debut': debut, 'date_fin': fin, 'motif': motif.text.trim()});
                    if (!c.mounted) return;
                    if (r['success'] == true) {
                      retenueInfo = r['avertissement'] != null ? '${r['avertissement']}' : null;
                      Navigator.pop(c, true);
                    } else {
                      setS(() => envoi = false);
                      finMessage(c, '${r['message']}', erreur: true);
                    }
                  },
            style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(vertical: 15)),
            child: Text(envoi ? 'Enregistrement…' : 'Enregistrer le congé', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]);
      });
    });
    motif.dispose();
    if (ok == true) {
      if (mounted) finMessage(context, retenueInfo ?? 'Congé enregistré.', erreur: retenueInfo != null);
      await _recharger();
    }
  }

  Future<void> _annuler(Map<String, dynamic> c) async {
    final oui = await finConfirmer(context, 'Annuler ce congé ?', '${c['nom']} : du ${_jour(c['date_debut'])} au ${_jour(c['date_fin'])}.', oui: 'Annuler le congé', danger: true);
    if (oui != true) return;
    final r = await FinanceService.annulerConge(c['id']);
    if (!mounted) return;
    if (r['success'] == true) {
      finMessage(context, 'Congé annulé.');
      await _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_charge) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
    if (_erreur != null) return _erreurEtRecharger(_erreur, () {
          setState(() => _charge = true);
          _recharger();
        });
    final auj = dateIso(DateTime.now());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FkRangeeKpi(cartes: [
        FkKpi(icone: Icons.beach_access_rounded, couleur: fkBleuVif, fond: const Color(0xFFE3EEFF), titre: "En congé aujourd'hui", valeur: '${_resume['en_cours'] ?? 0}', note: 'Employé(s)'),
        FkKpi(icone: Icons.event_available_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: 'Congés à venir', valeur: '${_resume['a_venir'] ?? 0}', note: 'Déjà planifiés'),
        FkKpi(icone: Icons.event_note_rounded, couleur: finOrange, fond: const Color(0xFFFFEFD6), titre: 'Congés enregistrés', valeur: '${_data.where((x) => x['statut'] == 'valide').length}', note: 'Tous types'),
      ]),
      const SizedBox(height: 14),
      FkPanneau(
        titre: 'Congés',
        icone: Icons.beach_access_rounded,
        padding: EdgeInsets.zero,
        action: _boutonAjout('Nouveau congé', _nouveau),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FkTableau(
            colonnes: const ['Employé', 'Type', 'Du', 'Au', 'Jours', 'Motif', 'Statut', 'Action'],
            poids: const [4, 3, 3, 3, 2, 4, 3, 2],
            largeurMin: 820,
            vide: 'Aucun congé enregistré.',
            lignes: [
              for (final c in _data)
                [
                  fkCell('${c['nom']}', gras: true),
                  fkCell(_typesConge['${c['type']}'] ?? '${c['type']}'),
                  fkCell(_jour(c['date_debut'])),
                  fkCell(_jour(c['date_fin'])),
                  fkCell('${c['jours']}', gras: true),
                  fkCell('${c['motif']}'.isEmpty ? '—' : '${c['motif']}'),
                  c['statut'] == 'annule'
                      ? FkEtiquette.gris('Annulé')
                      : ('${c['date_fin']}'.compareTo(auj) < 0 ? FkEtiquette.gris('Terminé') : ('${c['date_debut']}'.compareTo(auj) > 0 ? FkEtiquette.bleu('À venir') : FkEtiquette.vert('En cours'))),
                  c['statut'] == 'valide' ? IconButton(tooltip: 'Annuler', onPressed: () => _annuler(c), icon: const Icon(Icons.cancel_outlined, color: finRouge, size: 20)) : const SizedBox.shrink(),
                ],
            ],
          ),
        ]),
      ),
      const SizedBox(height: 14),
      FkPanneau(
        titre: 'Solde de congés payés $_annee',
        icone: Icons.pie_chart_rounded,
        padding: EdgeInsets.zero,
        child: FkTableau(
          colonnes: const ['Employé', 'Droit annuel', 'Pris', 'Reste'],
          poids: const [5, 3, 3, 3],
          largeurMin: 520,
          vide: 'Aucun employé actif.',
          lignes: [
            for (final e in _actifs)
              [
                fkCell(_nomEmp(e), gras: true),
                fkCell('${(_soldes['${e['id']}'] as Map?)?['droit'] ?? 30} j'),
                fkCell('${(_soldes['${e['id']}'] as Map?)?['pris'] ?? 0} j'),
                ((finNum((_soldes['${e['id']}'] as Map?)?['reste'] ?? 30)) < 0)
                    ? FkEtiquette.rouge('${(_soldes['${e['id']}'] as Map?)?['reste']} j')
                    : FkEtiquette.vert('${(_soldes['${e['id']}'] as Map?)?['reste'] ?? 30} j'),
              ],
          ],
        ),
      ),
      const SizedBox(height: 10),
      const FkInfo("Congé payé et maladie : le salaire ne change pas. Congé sans solde : une retenue (salaire ÷ 30 × jours) est ajoutée automatiquement au calcul des salaires des employés mensuels. Les professeurs, payés à l'heure, ne sont pas concernés. Le droit annuel est de 30 jours de congé payé."),
    ]);
  }
}

// ═══ ÉVALUATIONS ═══════════════════════════════════════════════════════════
const _criteres = {'ponctualite': 'Ponctualité', 'assiduite': 'Assiduité', 'qualite': 'Qualité du travail', 'relations': 'Relations', 'initiative': 'Initiative'};

class PersonnelEvaluationsTab extends StatefulWidget {
  final List<Map<String, dynamic>> employes;
  const PersonnelEvaluationsTab({super.key, required this.employes});
  @override
  State<PersonnelEvaluationsTab> createState() => _PersonnelEvaluationsTabState();
}

class _PersonnelEvaluationsTabState extends State<PersonnelEvaluationsTab> {
  List<Map<String, dynamic>> _data = [];
  Map<String, dynamic> _resume = {};
  bool _charge = true;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _recharger();
  }

  Future<void> _recharger() async {
    final r = await FinanceService.evaluations();
    if (!mounted) return;
    setState(() {
      _charge = false;
      if (r['success'] == true) {
        _erreur = null;
        _data = _liste(r['data']);
        _resume = Map<String, dynamic>.from((r['resume'] as Map?) ?? {});
      } else {
        _erreur = '${r['message']}';
      }
    });
  }

  List<Map<String, dynamic>> get _actifs => widget.employes.where((e) => e['statut'] != 'inactif').toList();

  Future<void> _nouvelle() async {
    if (_actifs.isEmpty) {
      finMessage(context, "Aucun employé actif. Ajoute d'abord du personnel.", erreur: true);
      return;
    }
    Map<String, dynamic>? emp;
    String date = dateIso(DateTime.now());
    final notes = {for (final k in _criteres.keys) k: TextEditingController()};
    final comm = TextEditingController();
    var envoi = false;
    final ok = await finFeuille<bool>(context, titre: 'Nouvelle évaluation', contenu: (c) {
      return StatefulBuilder(builder: (c, setS) {
        num? val(String k) {
          final v = num.tryParse(notes[k]!.text.replaceAll(',', '.'));
          return (v == null || v < 0 || v > 20) ? null : v;
        }
        final saisies = [for (final k in _criteres.keys) val(k)];
        final complet = saisies.every((v) => v != null);
        final moy = complet ? saisies.fold<num>(0, (t, v) => t + v!) / saisies.length : null;
        String appr(num m) => m >= 16 ? 'Excellent' : m >= 14 ? 'Très bien' : m >= 12 ? 'Bien' : m >= 10 ? 'Passable' : 'Insuffisant';
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FkSelect<Map<String, dynamic>>(libelle: 'Employé', requis: true, valeur: emp, options: _actifs, icone: Icons.person_rounded, texte: _nomEmp, onChange: (v) => setS(() => emp = v)),
          const SizedBox(height: 10),
          _champDate(c, "Date de l'évaluation", date, (v) => setS(() => date = v)),
          const SizedBox(height: 10),
          for (final k in _criteres.keys) ...[
            FkChamp(libelle: '${_criteres[k]} (sur 20)', requis: true, controller: notes[k], type: const TextInputType.numberWithOptions(decimal: true), suffixe: '/ 20', onChanged: (_) => setS(() {})),
            const SizedBox(height: 10),
          ],
          FkChamp(libelle: 'Commentaire (optionnel)', controller: comm, lignes: 3, indice: 'Points forts, axes d\'amélioration…'),
          if (moy != null) ...[
            const SizedBox(height: 10),
            FkInfo('Moyenne : ${moy.toStringAsFixed(2)} / 20 — ${appr(moy)}'),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: envoi
                ? null
                : () async {
                    if (emp == null || !complet) {
                      finMessage(c, "Choisis l'employé et note les 5 critères entre 0 et 20.", erreur: true);
                      return;
                    }
                    setS(() => envoi = true);
                    final r = await FinanceService.creerEvaluation({
                      'personnel_id': emp!['id'],
                      'date_eval': date,
                      'criteres': {for (final k in _criteres.keys) k: val(k)},
                      'commentaire': comm.text.trim(),
                    });
                    if (!c.mounted) return;
                    if (r['success'] == true) {
                      Navigator.pop(c, true);
                    } else {
                      setS(() => envoi = false);
                      finMessage(c, '${r['message']}', erreur: true);
                    }
                  },
            style: FilledButton.styleFrom(backgroundColor: fkBleuVif, padding: const EdgeInsets.symmetric(vertical: 15)),
            child: Text(envoi ? 'Enregistrement…' : "Enregistrer l'évaluation", style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]);
      });
    });
    for (final c in notes.values) {
      c.dispose();
    }
    comm.dispose();
    if (ok == true) {
      if (mounted) finMessage(context, 'Évaluation enregistrée.');
      await _recharger();
    }
  }

  Future<void> _voir(Map<String, dynamic> e) async {
    final cr = Map<String, dynamic>.from((e['criteres'] as Map?) ?? {});
    await finFeuille<void>(context, titre: 'Évaluation — ${e['nom']}', contenu: (c) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${_jour(e['date_eval'])} · ${e['periode']} · évaluée par ${e['evaluateur']}', style: const TextStyle(color: finGris, fontSize: 13)),
        const SizedBox(height: 12),
        for (final k in _criteres.keys)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [Expanded(child: Text(_criteres[k]!)), Text('${cr[k] ?? '—'} / 20', style: const TextStyle(fontWeight: FontWeight.w800))]),
          ),
        const Divider(),
        Row(children: [
          const Expanded(child: Text('Moyenne', style: TextStyle(fontWeight: FontWeight.w900))),
          Text('${finNum(e['moyenne']).toStringAsFixed(2)} / 20', style: const TextStyle(fontWeight: FontWeight.w900)),
        ]),
        const SizedBox(height: 6),
        Text('Appréciation : ${e['appreciation']}', style: const TextStyle(fontWeight: FontWeight.w800)),
        if ('${e['commentaire']}'.isNotEmpty) ...[const SizedBox(height: 10), Text('${e['commentaire']}')],
      ]);
    });
  }

  Future<void> _supprimer(Map<String, dynamic> e) async {
    final oui = await finConfirmer(context, 'Supprimer cette évaluation ?', '${e['nom']} — ${_jour(e['date_eval'])}.', oui: 'Supprimer', danger: true);
    if (oui != true) return;
    final r = await FinanceService.supprimerEvaluation(e['id']);
    if (!mounted) return;
    if (r['success'] == true) {
      finMessage(context, 'Évaluation supprimée.');
      await _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  FkEtiquette _etiquette(String a) => a == 'Excellent' || a == 'Très bien'
      ? FkEtiquette.vert(a)
      : a == 'Bien'
          ? FkEtiquette.bleu(a)
          : a == 'Passable'
              ? FkEtiquette.orange(a)
              : FkEtiquette.rouge(a);

  @override
  Widget build(BuildContext context) {
    if (_charge) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
    if (_erreur != null) return _erreurEtRecharger(_erreur, () {
          setState(() => _charge = true);
          _recharger();
        });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FkRangeeKpi(cartes: [
        FkKpi(icone: Icons.fact_check_rounded, couleur: fkBleuVif, fond: const Color(0xFFE3EEFF), titre: 'Évaluations', valeur: '${_resume['total'] ?? 0}', note: 'Enregistrées'),
        FkKpi(icone: Icons.star_rounded, couleur: const Color(0xFF6D4AFF), fond: const Color(0xFFEDE6FF), titre: 'Moyenne générale', valeur: '${finNum(_resume['moyenne'] ?? 0).toStringAsFixed(2)} / 20', note: 'Toutes évaluations'),
        FkKpi(icone: Icons.emoji_events_rounded, couleur: finVert, fond: const Color(0xFFD9F3E2), titre: 'Excellents', valeur: '${_resume['excellents'] ?? 0}', note: 'Moyenne ≥ 16'),
        FkKpi(icone: Icons.warning_amber_rounded, couleur: finRouge, fond: const Color(0xFFFFE0E0), titre: 'Insuffisants', valeur: '${_resume['insuffisants'] ?? 0}', note: 'Moyenne < 10'),
      ]),
      const SizedBox(height: 14),
      FkPanneau(
        titre: 'Évaluations du personnel',
        icone: Icons.fact_check_rounded,
        padding: EdgeInsets.zero,
        action: _boutonAjout('Nouvelle évaluation', _nouvelle),
        child: FkTableau(
          colonnes: const ['Employé', 'Date', 'Période', 'Moyenne', 'Appréciation', 'Évaluateur', 'Action'],
          poids: const [4, 3, 2, 3, 3, 4, 3],
          largeurMin: 820,
          vide: 'Aucune évaluation enregistrée.',
          lignes: [
            for (final e in _data)
              [
                fkCell('${e['nom']}', gras: true),
                fkCell(_jour(e['date_eval'])),
                fkCell('${e['periode']}'),
                fkCell('${finNum(e['moyenne']).toStringAsFixed(2)} / 20', gras: true),
                _etiquette('${e['appreciation']}'),
                fkCell('${e['evaluateur']}'),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(tooltip: 'Voir', onPressed: () => _voir(e), icon: const Icon(Icons.visibility_rounded, color: fkBleuVif, size: 20)),
                  IconButton(tooltip: 'Supprimer', onPressed: () => _supprimer(e), icon: const Icon(Icons.delete_outline_rounded, color: finRouge, size: 20)),
                ]),
              ],
          ],
        ),
      ),
    ]);
  }
}
