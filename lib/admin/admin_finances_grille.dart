// lib/admin/admin_finances_grille.dart
// Grille tarifaire (d'après la maquette) : UN tarif par filière et niveau,
// avec les frais d'inscription ET la scolarité totale (qui comprend l'inscription),
// découpée en tranches. Les frais de réinscription se règlent depuis le même écran.
import 'package:flutter/material.dart';
import '../pages/finance_kit.dart';
import '../pages/finance_ui.dart';
import '../services/api_service.dart';
import '../services/finance_service.dart';

class _Fil {
  final String id;
  final String nom;
  final String domaine;
  final List<String> niveaux;
  _Fil(this.id, this.nom, this.domaine, this.niveaux);
}

const String _tous = '__tous__';

String _anneeSuivante(String a) {
  final m = RegExp(r'(\d{4})\D+(\d{4})').firstMatch(a);
  if (m == null) return a;
  return '${int.parse(m.group(1)!) + 1}-${int.parse(m.group(2)!) + 1}';
}

class _TrEdit {
  final TextEditingController montant;
  DateTime? date;
  _TrEdit(String m, this.date) : montant = TextEditingController(text: m);
}

class AdminFinancesGrille extends StatefulWidget {
  final String? annee;
  final Future<void> Function(String annee) onChangeAnnee;
  const AdminFinancesGrille({super.key, required this.annee, required this.onChangeAnnee});
  @override
  State<AdminFinancesGrille> createState() => _AdminFinancesGrilleState();
}

class _AdminFinancesGrilleState extends State<AdminFinancesGrille> {
  List<Map<String, dynamic>> _grilles = [];
  List<_Fil> _filieres = [];
  List<Map<String, dynamic>> _fraisReins = [];
  bool _charge = true;
  String? _erreur;

  // table
  final TextEditingController _recherche = TextEditingController();
  int _page = 0;
  static const int _parPage = 5;
  Map<String, dynamic>? _apercu;

  // formulaire
  dynamic _editionId;
  String _filiereId = _tous;
  String _niveau = _tous;
  final TextEditingController _insc = TextEditingController();
  final TextEditingController _total = TextEditingController();
  int _nbTranches = 3;
  final List<_TrEdit> _tr = [];
  bool _manuel = false;
  bool _envoi = false;

  @override
  void initState() {
    super.initState();
    _reinitialiser(notifier: false);
    _recharger();
  }

  @override
  void didUpdateWidget(covariant AdminFinancesGrille old) {
    super.didUpdateWidget(old);
    if (old.annee != widget.annee) _recharger();
  }

  @override
  void dispose() {
    _recherche.dispose();
    _insc.dispose();
    _total.dispose();
    for (final t in _tr) {
      t.montant.dispose();
    }
    super.dispose();
  }

  Future<void> _recharger() async {
    final res = await Future.wait([
      FinanceService.grilles(widget.annee),
      ApiService.getFilieres(),
      FinanceService.fraisReinscription(),
    ]);
    if (!mounted) return;
    final r = res[0];
    final f = res[1];
    final fr = res[2];
    setState(() {
      _charge = false;
      if (r['success'] == true) {
        _grilles = ((r['data'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _erreur = null;
      } else {
        _erreur = '${r['message']}';
      }
      if (f['success'] == true) {
        _filieres = ((f['data'] as List?) ?? const []).map((e) {
          final j = Map<String, dynamic>.from(e as Map);
          final dom = ('${j['domaine_col'] ?? j['domaine'] ?? ''}').trim();
          return _Fil(
            '${j['id']}',
            '${j['nom'] ?? ''}',
            dom,
            ((j['niveaux'] as List?) ?? const []).map((x) => '$x').where((x) => x.trim().isNotEmpty).toList(),
          );
        }).toList();
      }
      if (fr['success'] == true) {
        _fraisReins = ((fr['frais'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      if (_apercu != null) {
        final m = _grilles.where((g) => '${g['id']}' == '${_apercu!['id']}');
        _apercu = m.isEmpty ? null : m.first;
      }
      if (_apercu == null) {
        for (final g in _grilles) {
          if (g['type'] == 'scolarite') {
            _apercu = g;
            break;
          }
        }
      }
    });
  }

  // ── Calculs d'affichage ───────────────────────────────────────
  String _nomFiliere(Map<String, dynamic> g) {
    if (g['filiere_id'] != null) {
      final f = _filieres.where((x) => x.id == '${g['filiere_id']}');
      return f.isEmpty ? 'Filière #${g['filiere_id']}' : f.first.nom;
    }
    if ('${g['domaine'] ?? ''}'.isNotEmpty) return '${g['domaine']}';
    return 'Toutes les filières';
  }

  String _niveauDe(Map<String, dynamic> g) => '${g['niveau'] ?? ''}'.isEmpty ? 'Tous niveaux' : '${g['niveau']}';

  num _inscDe(Map<String, dynamic> g) => g['type'] == 'inscription' ? finNum(g['montant_total']) : finNum(g['frais_inscription']);

  List<Map<String, dynamic>> get _filtrees {
    final q = _recherche.text.trim().toLowerCase();
    return _grilles.where((g) => q.isEmpty || _nomFiliere(g).toLowerCase().contains(q) || '${g['libelle']}'.toLowerCase().contains(q)).toList();
  }

  List<String> get _niveauxPossibles {
    final src = _filiereId == _tous ? _filieres : _filieres.where((f) => f.id == _filiereId);
    final s = <String>{};
    for (final f in src) {
      s.addAll(f.niveaux);
    }
    return s.toList()..sort();
  }

  // ── Formulaire ────────────────────────────────────────────────
  int _num(String t) => int.tryParse(t.replaceAll(RegExp(r'\s'), '')) ?? 0;

  void _reinitialiser({bool notifier = true}) {
    void f() {
      _editionId = null;
      _filiereId = _tous;
      _niveau = _tous;
      _insc.clear();
      _total.clear();
      _nbTranches = 3;
      _manuel = false;
      _tr.clear();
      _repartir();
    }

    if (notifier) {
      setState(f);
    } else {
      f();
    }
  }

  // Découpe la scolarité totale en tranches égales (la dernière prend le reste).
  void _repartir() {
    final garder = _tr.map((t) => t.date).toList();
    _tr.clear();
    if (_nbTranches <= 0) return;
    final total = _num(_total.text);
    final base = total ~/ _nbTranches;
    for (var i = 0; i < _nbTranches; i++) {
      final m = i == _nbTranches - 1 ? total - base * (_nbTranches - 1) : base;
      _tr.add(_TrEdit(total > 0 ? '$m' : '', i < garder.length ? garder[i] : null));
    }
    _manuel = false;
  }

  void _modifier(Map<String, dynamic> g) {
    if (g['type'] != 'scolarite') {
      finMessage(context, "Cette ancienne ligne sera remplacée dès que tu enregistres le tarif complet de la filière (inscription + scolarité).");
    }
    setState(() {
      _editionId = g['type'] == 'scolarite' ? g['id'] : null;
      _filiereId = g['filiere_id'] == null ? _tous : '${g['filiere_id']}';
      _niveau = '${g['niveau'] ?? ''}'.isEmpty ? _tous : '${g['niveau']}';
      _insc.text = _inscDe(g) > 0 ? '${_inscDe(g).round()}' : '';
      _total.text = g['type'] == 'scolarite' ? '${finNum(g['montant_total']).round()}' : '';
      _tr.clear();
      final tr = ((g['tranches'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (g['type'] == 'scolarite') {
        _nbTranches = tr.length;
        for (final t in tr) {
          _tr.add(_TrEdit('${finNum(t['montant']).round()}', DateTime.tryParse('${t['echeance'] ?? ''}')));
        }
        _manuel = true;
      } else {
        _nbTranches = 3;
        _repartir();
      }
      _apercu = g;
    });
  }

  Future<void> _enregistrer() async {
    final annee = widget.annee;
    if (annee == null || annee.isEmpty) {
      finMessage(context, "Aucune année académique n'est sélectionnée.", erreur: true);
      return;
    }
    final total = _num(_total.text);
    final insc = _num(_insc.text);
    if (total <= 0) {
      finMessage(context, 'Saisis les frais de scolarité totale.', erreur: true);
      return;
    }
    if (insc > total) {
      finMessage(context, "Les frais d'inscription ne peuvent pas dépasser la scolarité totale : elle les comprend déjà.", erreur: true);
      return;
    }
    final somme = _tr.fold<int>(0, (s, t) => s + _num(t.montant.text));
    if (_tr.isNotEmpty && somme != total) {
      finMessage(context, 'La somme des tranches (${fcfa(somme)}) doit égaler la scolarité totale (${fcfa(total)}).', erreur: true);
      return;
    }
    final fil = _filiereId == _tous ? null : _filieres.firstWhere((f) => f.id == _filiereId, orElse: () => _Fil('', '', '', const []));
    final lib = _editionId != null
        ? '${_grilles.firstWhere((g) => g['id'] == _editionId, orElse: () => {'libelle': ''})['libelle']}'
        : 'Scolarité${_niveau == _tous ? '' : ' $_niveau'}${fil == null ? '' : ' ${fil.nom}'}';
    setState(() => _envoi = true);
    final corps = {
      'annee_academique': annee,
      'type': 'scolarite',
      'libelle': lib.trim().isEmpty ? 'Scolarité' : lib.trim(),
      'domaine': null,
      'filiere_id': _filiereId == _tous ? null : _filiereId,
      'niveau': _niveau == _tous ? null : _niveau,
      'montant_total': total,
      'frais_inscription': insc,
      'actif': true,
      'tranches': [
        for (var i = 0; i < _tr.length; i++)
          {
            'libelle': 'Tranche ${i + 1}',
            'montant': _num(_tr[i].montant.text),
            'echeance': _tr[i].date == null ? null : dateIso(_tr[i].date!),
          }
      ],
    };
    final r = _editionId == null ? await FinanceService.creerGrille(corps) : await FinanceService.modifierGrille(_editionId, corps);
    if (!mounted) return;
    if (r['success'] != true) {
      setState(() => _envoi = false);
      finMessage(context, '${r['message']}', erreur: true);
      return;
    }
    // Les anciennes lignes « Frais d'inscription » séparées de la même filière/niveau sont remplacées.
    for (final g in List<Map<String, dynamic>>.from(_grilles)) {
      if (g['type'] == 'inscription' &&
          '${g['filiere_id'] ?? ''}' == (_filiereId == _tous ? '' : _filiereId) &&
          '${g['niveau'] ?? ''}' == (_niveau == _tous ? '' : _niveau)) {
        await FinanceService.supprimerGrille(g['id']);
      }
    }
    if (!mounted) return;
    setState(() => _envoi = false);
    finMessage(context, 'Tarif enregistré.');
    _reinitialiser();
    await _recharger();
  }

  Future<void> _supprimer(Map<String, dynamic> g) async {
    final oui = await finConfirmer(
      context,
      'Supprimer ce tarif ?',
      '« ${g['libelle']} » disparaîtra de la situation de tous les étudiants concernés. Les versements déjà reçus sont conservés.',
      oui: 'Supprimer',
      danger: true,
    );
    if (!oui) return;
    final r = await FinanceService.supprimerGrille(g['id']);
    if (!mounted) return;
    if (r['success'] == true) {
      if (_editionId == g['id']) _reinitialiser();
      await _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  Future<void> _detail(Map<String, dynamic> g) async {
    final tr = ((g['tranches'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${_nomFiliere(g)} · ${_niveauDe(g)}'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("Frais d'inscription : ${fcfa(_inscDe(g))}", style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Scolarité totale : ${g['type'] == 'scolarite' ? fcfa(g['montant_total']) : '—'}', style: const TextStyle(fontWeight: FontWeight.w700)),
          const Text("(l'inscription est comprise dans la scolarité)", style: TextStyle(fontSize: 12, color: finGris)),
          const SizedBox(height: 12),
          if (tr.isEmpty)
            const Text('Paiement en une fois', style: TextStyle(color: finGris))
          else
            for (final t in tr)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('${t['libelle'] ?? 'Tranche ${t['numero']}'} : ${fcfa(t['montant'])}${t['echeance'] == null ? '' : ' · avant le ${dateFr(t['echeance'])}'}'),
              ),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fermer'))],
      ),
    );
  }

  Future<void> _dupliquer() async {
    final a = widget.annee ?? '';
    final ctrl = TextEditingController(text: _anneeSuivante(a));
    final vers = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Copier la grille'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("Copie tous les tarifs de $a vers la nouvelle année. Les dates d'échéance sont décalées d'un an.",
              style: const TextStyle(fontSize: 13, color: finGris)),
          const SizedBox(height: 12),
          TextField(controller: ctrl, decoration: fkDeco(indice: 'Format : 2027-2028')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Copier')),
        ],
      ),
    );
    if (vers == null || vers.isEmpty) return;
    final r = await FinanceService.dupliquerAnnee(a, vers);
    if (!mounted) return;
    if (r['success'] == true) {
      finMessage(context, '${r['copiees']} tarif(s) copié(s) vers $vers.');
      await widget.onChangeAnnee(vers);
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  // Frais de réinscription par niveau
  Future<void> _fraisReinscription() async {
    final niveaux = <String>{..._fraisReins.map((f) => '${f['niveau']}')};
    for (final f in _filieres) {
      niveaux.addAll(f.niveaux);
    }
    final liste = niveaux.toList()..sort();
    final ctrls = {
      for (final n in liste)
        n: TextEditingController(text: () {
          final m = _fraisReins.where((f) => '${f['niveau']}' == n);
          return m.isEmpty ? '' : '${finNum(m.first['montant']).round()}';
        }())
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Frais de réinscription'),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Montant à payer pour passer au niveau suivant, par niveau.', style: TextStyle(fontSize: 13, color: finGris)),
              const SizedBox(height: 12),
              if (liste.isEmpty) const Text('Aucun niveau trouvé.', style: TextStyle(color: finGris)),
              for (final n in liste)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FkChamp(libelle: n, controller: ctrls[n], type: TextInputType.number, suffixe: 'FCFA'),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    final corps = <Map<String, dynamic>>[];
    for (final e in ctrls.entries) {
      final t = e.value.text.replaceAll(RegExp(r'\s'), '');
      if (t.isNotEmpty) corps.add({'niveau': e.key, 'montant': int.tryParse(t) ?? 0});
    }
    if (ok != true || !mounted) return;
    final r = await FinanceService.enregistrerFraisReinscription(corps);
    if (!mounted) return;
    if (r['success'] == true) {
      finMessage(context, 'Frais de réinscription enregistrés.');
      await _recharger();
    } else {
      finMessage(context, '${r['message']}', erreur: true);
    }
  }

  // ═══ Interface ═══════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    if (_charge) return const Center(child: CircularProgressIndicator());
    return Container(
      color: fkFond,
      child: LayoutBuilder(builder: (context, c) {
        final large = c.maxWidth >= 1000;
        final gauche = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _panneauTable(),
          const SizedBox(height: 16),
          _bas(c.maxWidth >= 700),
        ]);
        return ListView(padding: EdgeInsets.all(c.maxWidth < 700 ? 12 : 22), children: [
          FkEntete(
            icone: Icons.storage_rounded,
            titre: 'Grille tarifaire',
            sousTitre: 'Gérez les frais de scolarité par filière, niveau et type de paiement. Année ${widget.annee ?? ''}.',
            libelleBouton: 'Nouveau tarif',
            onBouton: () => _reinitialiser(),
          ),
          if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_erreur!, style: const TextStyle(color: finRouge))),
          const SizedBox(height: 16),
          _kpis(),
          const SizedBox(height: 16),
          if (large)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: gauche),
              const SizedBox(width: 16),
              SizedBox(width: 380, child: _formulaire()),
            ])
          else ...[
            _formulaire(),
            const SizedBox(height: 16),
            gauche,
          ],
        ]);
      }),
    );
  }

  Widget _kpis() {
    final sco = _grilles.where((g) => g['type'] == 'scolarite' && g['actif'] != false).toList();
    final inscs = <num>{
      for (final g in _grilles.where((g) => g['actif'] != false)) if (_inscDe(g) > 0) _inscDe(g)
    }.toList()
      ..sort();
    final moy = sco.isEmpty ? 0 : sco.fold<num>(0, (s, g) => s + finNum(g['montant_total'])) / sco.length;
    final nbFil = sco.map((g) => '${g['filiere_id'] ?? ''}').where((x) => x.isNotEmpty).toSet().length;
    final nbNiv = sco.map((g) => '${g['niveau'] ?? ''}').where((x) => x.isNotEmpty).toSet().length;
    final reins = _fraisReins.map((f) => finNum(f['montant'])).where((m) => m > 0).toSet().toList()..sort();
    return FkRangeeKpi(cartes: [
      FkKpi(
        icone: Icons.school_rounded,
        couleur: fkBleuVif,
        fond: const Color(0xFFDCEBFF),
        titre: "Frais d'inscription",
        valeur: inscs.isEmpty ? '—' : (inscs.length == 1 ? fcfa(inscs.first) : 'Dès ${fcfa(inscs.first)}'),
        note: inscs.isEmpty ? 'Non défini' : (inscs.length == 1 ? '(Tous niveaux)' : 'Selon la filière'),
      ),
      GestureDetector(
        onTap: FinDroits.peut('grille') ? _fraisReinscription : null,
        child: FkKpi(
          icone: Icons.autorenew_rounded,
          couleur: finVert,
          fond: const Color(0xFFD9F3E2),
          titre: 'Frais de réinscription',
          valeur: reins.isEmpty ? '—' : (reins.length == 1 ? fcfa(reins.first) : 'Dès ${fcfa(reins.first)}'),
          note: reins.isEmpty ? (FinDroits.peut('grille') ? 'Touchez pour définir' : 'Non défini') : (reins.length == 1 ? '(Tous niveaux) · modifier' : 'Selon le niveau · modifier'),
        ),
      ),
      FkKpi(
        icone: Icons.savings_rounded,
        couleur: finOrange,
        fond: const Color(0xFFFFEBC9),
        titre: 'Montant moyen scolarité',
        valeur: sco.isEmpty ? '—' : fcfa(moy),
      ),
      FkKpi(
        icone: Icons.groups_rounded,
        couleur: const Color(0xFF6D4AFF),
        fond: const Color(0xFFE6E0FF),
        titre: 'Filières configurées',
        valeur: '$nbFil',
        note: 'Niveaux gérés : $nbNiv',
      ),
    ]);
  }

  Widget _panneauTable() {
    final toutes = _filtrees;
    final pages = (toutes.length / _parPage).ceil().clamp(1, 9999);
    final page = _page.clamp(0, pages - 1);
    final debut = page * _parPage;
    final vue = toutes.skip(debut).take(_parPage).toList();
    final peutEcrire = FinDroits.peut('grille');
    return FkPanneau(
      titre: 'Tarifs par filière et niveau',
      icone: Icons.view_list_rounded,
      action: peutEcrire
          ? TextButton.icon(
              onPressed: _dupliquer,
              icon: const Icon(Icons.copy_all_rounded, size: 16, color: Colors.white),
              label: const Text('Copier vers une autre année', style: TextStyle(color: Colors.white, fontSize: 12)),
            )
          : null,
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: TextField(
            controller: _recherche,
            onChanged: (_) => setState(() => _page = 0),
            decoration: fkDeco(indice: 'Rechercher une filière…', icone: Icons.search_rounded),
          ),
        ),
        FkTableau(
          colonnes: const ['Filière', 'Niveau', "Frais d'inscription", 'Frais de scolarité', 'Tranches', 'Statut', 'Actions'],
          poids: const [4, 2, 3, 3, 2, 2, 3],
          largeurMin: 760,
          vide: 'Aucun tarif pour cette année. Utilise « Configurer un nouveau tarif ».',
          lignes: [
            for (final g in vue)
              [
                Row(children: [
                  const Icon(Icons.menu_book_rounded, size: 18, color: fkBleuVif),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      fkCell(_nomFiliere(g), gras: true),
                      if (g['type'] != 'scolarite') Text(g['type'] == 'inscription' ? 'Ancienne ligne d\'inscription' : '${g['libelle']}', style: const TextStyle(fontSize: 11, color: finOrange)),
                    ]),
                  ),
                ]),
                FkEtiquette.bleu(_niveauDe(g)),
                fkCell(_inscDe(g) > 0 ? fcfa(_inscDe(g)) : '—', gras: true),
                fkCell(g['type'] == 'inscription' ? '—' : fcfa(g['montant_total']), gras: true),
                fkCell(g['type'] == 'inscription' ? '—' : (((g['tranches'] as List?) ?? const []).isEmpty ? '1 fois' : '${(g['tranches'] as List).length} tranches')),
                g['actif'] == false ? FkEtiquette.gris('Inactif') : FkEtiquette.vert('● Actif'),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  _icone(Icons.visibility_outlined, () => _detail(g)),
                  if (peutEcrire) _icone(Icons.edit_outlined, () => _modifier(g)),
                  if (peutEcrire) _icone(Icons.delete_outline_rounded, () => _supprimer(g), couleur: finRouge),
                ]),
              ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Row(children: [
            Expanded(
              child: Text(
                toutes.isEmpty ? 'Aucune entrée' : 'Affichage de ${debut + 1} à ${debut + vue.length} sur ${toutes.length} entrées',
                style: const TextStyle(fontSize: 12.5, color: finTexte),
              ),
            ),
            _icone(Icons.chevron_left_rounded, page > 0 ? () => setState(() => _page = page - 1) : null),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(color: fkBleuVif, borderRadius: BorderRadius.circular(6)),
              child: Text('${page + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
            ),
            _icone(Icons.chevron_right_rounded, page < pages - 1 ? () => setState(() => _page = page + 1) : null),
          ]),
        ),
      ]),
    );
  }

  Widget _icone(IconData i, VoidCallback? onTap, {Color couleur = fkBleuVif}) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          margin: const EdgeInsets.only(right: 4),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(border: Border.all(color: fkBordure), borderRadius: BorderRadius.circular(8)),
          child: Icon(i, size: 17, color: onTap == null ? finGris : couleur),
        ),
      );

  Widget _bas(bool cote) {
    final infos = FkPanneau(
      titre: 'Informations utiles',
      icone: Icons.info_rounded,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final t in const [
          "Les frais d'inscription sont compris dans la scolarité totale.",
          "Le premier paiement d'un nouvel étudiant couvre au moins les frais d'inscription.",
          'Les étudiants en retard apparaissent dans « Impayés & relances ».',
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.check_circle_rounded, size: 18, color: fkBleuVif),
              const SizedBox(width: 8),
              Expanded(child: Text(t, style: const TextStyle(fontSize: 13))),
            ]),
          ),
      ]),
    );
    final g = _apercu;
    final tr = ((g?['tranches'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final apercu = FkPanneau(
      titre: g == null ? 'Aperçu du tarif' : 'Aperçu du tarif – ${_niveauDe(g)} ${_nomFiliere(g)}',
      icone: Icons.bar_chart_rounded,
      child: g == null
          ? const Text('Sélectionne un tarif pour voir son aperçu.', style: TextStyle(color: finGris))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(fcfa(g['montant_total']), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: fkMarine))),
                Column(children: [
                  Text(tr.isEmpty ? '1 fois' : '${tr.length} tranches', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Row(children: [
                    for (var i = 0; i < tr.length; i++)
                      Container(
                        margin: const EdgeInsets.only(left: 5),
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(color: i == tr.length - 1 && tr.length > 1 ? finJaune : fkBleuVif, shape: BoxShape.circle),
                      ),
                  ]),
                ]),
              ]),
              const SizedBox(height: 10),
              Text("dont ${fcfa(_inscDe(g))} de frais d'inscription", style: const TextStyle(fontSize: 12.5, color: finGris)),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: () => _detail(g),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: const Text('Voir le détail'),
                ),
              ),
            ]),
    );
    if (!cote) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [infos, const SizedBox(height: 16), apercu]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: infos),
      const SizedBox(width: 16),
      Expanded(child: apercu),
    ]);
  }

  Widget _formulaire() {
    if (!FinDroits.peut('grille')) {
      return const FkPanneau(
        titre: 'Grille en lecture seule',
        icone: Icons.lock_outline_rounded,
        child: Text('Seul le Responsable Finance peut modifier les tarifs.', style: TextStyle(color: finGris)),
      );
    }
    final somme = _tr.fold<int>(0, (s, t) => s + _num(t.montant.text));
    final total = _num(_total.text);
    final ecart = total - somme;
    final filieres = <String>[_tous, ..._filieres.map((f) => f.id)];
    final niveaux = <String>[_tous, ..._niveauxPossibles];
    return FkPanneau(
      titre: _editionId == null ? 'Configurer un nouveau tarif' : 'Modifier le tarif',
      icone: Icons.add_box_rounded,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FkSelect<String>(
          libelle: 'Filière',
          requis: true,
          valeur: _filiereId,
          options: filieres,
          icone: Icons.laptop_chromebook_rounded,
          texte: (v) => v == _tous ? 'Toutes les filières' : _filieres.firstWhere((f) => f.id == v, orElse: () => _Fil(v, 'Filière', '', const [])).nom,
          onChange: (v) => setState(() {
            _filiereId = v;
            if (_niveau != _tous && !_niveauxPossibles.contains(_niveau)) _niveau = _tous;
          }),
        ),
        const SizedBox(height: 12),
        FkSelect<String>(
          libelle: "Niveau d'étude",
          requis: true,
          valeur: _niveau,
          options: niveaux,
          icone: Icons.school_outlined,
          texte: (v) => v == _tous ? 'Tous niveaux' : v,
          onChange: (v) => setState(() => _niveau = v),
        ),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: FkChamp(libelle: "Frais d'inscription", requis: true, controller: _insc, type: TextInputType.number, suffixe: 'FCFA', onChanged: (_) => setState(() {}))),
          const SizedBox(width: 10),
          Expanded(
            child: FkChamp(
              libelle: 'Scolarité totale',
              requis: true,
              controller: _total,
              type: TextInputType.number,
              suffixe: 'FCFA',
              onChanged: (_) => setState(() {
                if (!_manuel) _repartir();
              }),
            ),
          ),
        ]),
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text("La scolarité totale comprend déjà les frais d'inscription.", style: TextStyle(fontSize: 11.5, color: finGris)),
        ),
        const SizedBox(height: 12),
        FkSelect<int>(
          libelle: 'Nombre de tranches',
          requis: true,
          valeur: _nbTranches,
          options: const [0, 1, 2, 3, 4, 5, 6],
          texte: (v) => v == 0 ? 'Paiement en une fois' : '$v',
          onChange: (v) => setState(() {
            _nbTranches = v;
            _repartir();
          }),
        ),
        if (_tr.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Row(children: [
            Icon(Icons.layers_rounded, size: 18, color: fkMarine),
            SizedBox(width: 6),
            Text('Détail des tranches', style: TextStyle(fontWeight: FontWeight.w800, color: fkMarine)),
          ]),
          const SizedBox(height: 8),
          for (var i = 0; i < _tr.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                SizedBox(width: 74, child: Text('Tranche ${i + 1} :', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                Expanded(
                  flex: 5,
                  child: TextField(
                    controller: _tr[i].montant,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() => _manuel = true),
                    decoration: fkDeco(suffixe: 'FCFA'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 5,
                  child: InkWell(
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _tr[i].date ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (d != null) setState(() => _tr[i].date = d);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: fkBordure)),
                      child: Row(children: [
                        const Icon(Icons.calendar_today_outlined, size: 15, color: finGris),
                        const SizedBox(width: 5),
                        Expanded(child: Text(_tr[i].date == null ? 'Échéance' : dateFr(dateIso(_tr[i].date!)), style: const TextStyle(fontSize: 12.5))),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          if (total > 0)
            Text(
              ecart == 0 ? 'Somme exacte' : (ecart > 0 ? 'Reste à répartir : ${fcfa(ecart)}' : 'Dépasse de ${fcfa(-ecart)}'),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ecart == 0 ? finVert : finRouge),
            ),
        ],
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _envoi ? null : () => _reinitialiser(),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Réinitialiser'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), foregroundColor: fkBleuVif),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: _envoi ? null : _enregistrer,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(_envoi ? 'Enregistrement…' : 'Enregistrer'),
              style: FilledButton.styleFrom(backgroundColor: fkMarine, padding: const EdgeInsets.symmetric(vertical: 14)),
            ),
          ),
        ]),
      ]),
    );
  }
}
