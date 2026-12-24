// lib/services/finance_service.dart
// Appels du module Finances. Contrairement aux helpers génériques d'ApiService,
// celui-ci conserve le message d'erreur du serveur (ex. « Le montant dépasse… »).
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';

/// Droits de l'utilisateur connecté dans le module Finances (chargés à l'ouverture de l'écran).
/// admin = direction/administration (tout) ; caisse = personnel de caisse (encaisser, clôturer, journal).
class FinDroits {
  FinDroits._();
  static bool admin = true;
  static bool caisse = true;
  static String role = '';
  /// Actions autorisées pour cette personne (liste envoyée par le serveur).
  static Set<String> caps = {};
  /// Vrai si la personne a le droit d'effectuer l'action (ex. 'remises', 'annuler').
  static bool peut(String action) => admin || caps.contains(action);
}

/// Paramètres financiers chargés une fois à l'ouverture (moyens de paiement actifs).
class FinParams {
  FinParams._();
  static Set<String>? _actifs;
  static Future<void> charger() async {
    final r = await FinanceService.parametres();
    if (r['success'] == true) {
      final l = (r['parametres']?['moyens'] as List?) ?? const [];
      _actifs = {for (final m in l) if (m['actif'] != false) '${m['cle']}'};
    }
  }
  static void memoriser(Map<String, dynamic> parametres) {
    final l = (parametres['moyens'] as List?) ?? const [];
    _actifs = {for (final m in l) if (m['actif'] != false) '${m['cle']}'};
  }
  /// Garde seulement les moyens de paiement actifs (tous si les paramètres ne sont pas chargés).
  static List<String> modes(Iterable<String> tous) {
    final a = _actifs;
    final l = tous.where((k) => a == null || a.contains(k)).toList();
    return l.isEmpty ? tous.toList() : l;
  }
}

class FinanceService {
  FinanceService._();

  static Future<Map<String, dynamic>> _appel(
    String methode,
    String chemin, {
    Map<String, dynamic>? corps,
    Map<String, String>? requete,
  }) async {
    try {
      final headers = await ApiService.getHeaders();
      var uri = Uri.parse('${ApiService.baseUrl}/finances$chemin');
      if (requete != null && requete.isNotEmpty) {
        uri = uri.replace(queryParameters: requete);
      }
      late http.Response r;
      switch (methode) {
        case 'POST':
          r = await http.post(uri, headers: headers, body: jsonEncode(corps ?? {}));
          break;
        case 'PUT':
          r = await http.put(uri, headers: headers, body: jsonEncode(corps ?? {}));
          break;
        case 'DELETE':
          r = await http.delete(uri, headers: headers);
          break;
        default:
          r = await http.get(uri, headers: headers);
      }
      Map<String, dynamic> body = {};
      try {
        final d = jsonDecode(utf8.decode(r.bodyBytes));
        if (d is Map<String, dynamic>) body = d;
      } catch (_) {}
      final ok = r.statusCode >= 200 && r.statusCode < 300 && body['success'] != false;
      return {
        ...body,
        'success': ok,
        'status': r.statusCode,
        if (!ok) 'message': body['message'] ?? 'Erreur (${r.statusCode}).',
      };
    } catch (_) {
      return {'success': false, 'message': 'Serveur injoignable. Vérifie ta connexion.'};
    }
  }

  static Map<String, String> _q(Map<String, String?> m) =>
      {for (final e in m.entries) if (e.value != null && e.value!.isNotEmpty) e.key: e.value!};

  // ── Inscription d'un étudiant par la Finance ───────────────
  static Future<Map<String, dynamic>> optionsInscription() => _appel('GET', '/inscription/options');
  static Future<Map<String, dynamic>> fraisInscription(String filiereId, String? niveau, {String? annee}) =>
      _appel('GET', '/inscription/frais', requete: _q({'filiere_id': filiereId, 'niveau': niveau, 'annee': annee}));
  static Future<Map<String, dynamic>> inscrireAvecPaiement(Map<String, dynamic> etudiant, Map<String, dynamic> paiement, {Map<String, dynamic>? affectation}) =>
      _appel('POST', '/inscription', corps: {'etudiant': etudiant, 'paiement': paiement, if (affectation != null) ...affectation});
  static Future<Map<String, dynamic>> reinscriptionsHorsListe(String q) =>
      _appel('GET', '/reinscriptions/hors-liste', requete: {'q': q});
  static Future<Map<String, dynamic>> creerReinscriptionHorsListe(Map<String, dynamic> corps) =>
      _appel('POST', '/reinscriptions/hors-liste', corps: corps);

  static Future<Map<String, dynamic>> inscriptionsResume(String? annee) =>
      _appel('GET', '/inscriptions/resume', requete: _q({'annee': annee}));
  static Future<Map<String, dynamic>> inscriptions({String? annee, String? type, String? q}) =>
      _appel('GET', '/inscriptions', requete: _q({'annee': annee, 'type': type, 'q': q}));
  static Future<Map<String, dynamic>> reinscriptions({String statut = 'attente'}) =>
      _appel('GET', '/reinscriptions', requete: {'statut': statut});
  static Future<Map<String, dynamic>> validerReinscription(dynamic id, Map<String, dynamic> corps) =>
      _appel('POST', '/reinscriptions/$id/valider', corps: corps);
  static Future<Map<String, dynamic>> refuserReinscription(dynamic id, String motif) =>
      _appel('POST', '/reinscriptions/$id/refuser', corps: {'motif': motif});

  // ── Administration ──────────────────────────────────────────
  static Future<Map<String, dynamic>> rapport(String? annee) =>
      _appel('GET', '/rapport', requete: _q({'annee': annee}));

  static Future<Map<String, dynamic>> grilles(String? annee) =>
      _appel('GET', '/grilles', requete: _q({'annee': annee}));
  static Future<Map<String, dynamic>> creerGrille(Map<String, dynamic> g) =>
      _appel('POST', '/grilles', corps: g);
  static Future<Map<String, dynamic>> modifierGrille(dynamic id, Map<String, dynamic> g) =>
      _appel('PUT', '/grilles/$id', corps: g);
  static Future<Map<String, dynamic>> supprimerGrille(dynamic id) =>
      _appel('DELETE', '/grilles/$id');
  /// Envoie la photo d'identité (carte scolaire) : elle n'est PAS la photo de profil du compte.
  static Future<Map<String, dynamic>> envoyerPhotoCarte(dynamic etudiantId, List<int> octets, String nom) async {
    try {
      final token = await ApiService.getToken();
      final req = http.MultipartRequest('POST', Uri.parse('${ApiService.baseUrl}/etudiants/$etudiantId/photo'));
      req.headers['Authorization'] = 'Bearer $token';
      req.files.add(http.MultipartFile.fromBytes('file', octets, filename: nom));
      final r = await http.Response.fromStream(await req.send());
      final d = jsonDecode(utf8.decode(r.bodyBytes));
      final ok = r.statusCode == 200 && d is Map && d['success'] == true;
      return {'success': ok, if (!ok) 'message': (d is Map ? d['message'] : null) ?? 'Erreur (${r.statusCode}).'};
    } catch (_) {
      return {'success': false, 'message': 'Serveur injoignable.'};
    }
  }

  static Future<Map<String, dynamic>> fraisReinscription() => _appel('GET', '/frais-reinscription');
  static Future<Map<String, dynamic>> enregistrerFraisReinscription(List<Map<String, dynamic>> frais) =>
      _appel('PUT', '/frais-reinscription', corps: {'frais': frais});
  static Future<Map<String, dynamic>> dupliquerAnnee(String de, String vers) =>
      _appel('POST', '/grilles/dupliquer', corps: {'de': de, 'vers': vers});

  static Future<Map<String, dynamic>> etudiants({String? annee, String? filiereId, String? niveau, String? q, String? statut}) =>
      _appel('GET', '/etudiants',
          requete: _q({'annee': annee, 'filiere_id': filiereId, 'niveau': niveau, 'q': q, 'statut': statut}));
  static Future<Map<String, dynamic>> detailEtudiant(dynamic id, String? annee) =>
      _appel('GET', '/etudiants/$id', requete: _q({'annee': annee}));

  static Future<Map<String, dynamic>> encaisser(Map<String, dynamic> v, {String? annee}) =>
      _appel('POST', '/versements${annee == null ? '' : '?annee=$annee'}', corps: v);
  static Future<Map<String, dynamic>> annulerVersement(dynamic id, String motif) =>
      _appel('POST', '/versements/$id/annuler', corps: {'motif': motif});
  static Future<Map<String, dynamic>> recu(dynamic versementId, {bool apercu = false}) =>
      _appel('GET', '/versements/$versementId/recu', requete: apercu ? {'apercu': '1'} : null);
  static Future<Map<String, dynamic>> budgets(String? annee) => _appel('GET', '/budgets', requete: annee == null ? null : {'annee': annee});
  static Future<Map<String, dynamic>> enregistrerBudgets(String? annee, Map<String, num> b) => _appel('PUT', '/budgets${annee == null ? '' : '?annee=$annee'}', corps: {'budgets': b});
  static Future<Map<String, dynamic>> parametres() => _appel('GET', '/parametres');
  static Future<Map<String, dynamic>> enregistrerParametres(Map<String, dynamic> p) => _appel('PUT', '/parametres', corps: {'parametres': p});
  static Future<Map<String, dynamic>> reinitialiserParametres() => _appel('POST', '/parametres/reinitialiser');
  static Future<Map<String, dynamic>> historiqueParametres() => _appel('GET', '/parametres/historique');
  static Future<Map<String, dynamic>> appliquerBlocageAuto() => _appel('POST', '/parametres/blocage-auto');
  static Future<Map<String, dynamic>> personnel(String mois) => _appel('GET', '/personnel', requete: {'mois': mois});
  static Future<Map<String, dynamic>> importerComptes() => _appel('POST', '/personnel/importer');
  static Future<Map<String, dynamic>> creerEmploye(Map<String, dynamic> e) => _appel('POST', '/personnel', corps: e);
  static Future<Map<String, dynamic>> modifierEmploye(dynamic id, Map<String, dynamic> e) => _appel('PUT', '/personnel/$id', corps: e);
  static Future<Map<String, dynamic>> supprimerEmploye(dynamic id) => _appel('DELETE', '/personnel/$id');
  static Future<Map<String, dynamic>> salairesEmploye(dynamic id) => _appel('GET', '/personnel/$id/salaires');
  static Future<Map<String, dynamic>> salairesMois(String mois) => _appel('GET', '/salaires/$mois');
  static Future<Map<String, dynamic>> enregistrerSalaires(String mois, List<Map<String, dynamic>> lignes) => _appel('PUT', '/salaires/$mois', corps: {'lignes': lignes});
  static Future<Map<String, dynamic>> verserSalaires(String mois, String mode) => _appel('POST', '/salaires/$mois/verser', corps: {'mode': mode});
  // Personnel : avances, congés, évaluations
  static Future<Map<String, dynamic>> avances() => _appel('GET', '/rh/avances');
  static Future<Map<String, dynamic>> creerAvance(Map<String, dynamic> a) => _appel('POST', '/rh/avances', corps: a);
  static Future<Map<String, dynamic>> annulerAvance(dynamic id) => _appel('DELETE', '/rh/avances/$id');
  static Future<Map<String, dynamic>> conges() => _appel('GET', '/rh/conges');
  static Future<Map<String, dynamic>> creerConge(Map<String, dynamic> c) => _appel('POST', '/rh/conges', corps: c);
  static Future<Map<String, dynamic>> annulerConge(dynamic id) => _appel('DELETE', '/rh/conges/$id');
  static Future<Map<String, dynamic>> evaluations() => _appel('GET', '/rh/evaluations');
  static Future<Map<String, dynamic>> creerEvaluation(Map<String, dynamic> e) => _appel('POST', '/rh/evaluations', corps: e);
  static Future<Map<String, dynamic>> supprimerEvaluation(dynamic id) => _appel('DELETE', '/rh/evaluations/$id');
  static Future<Map<String, dynamic>> recusResume() => _appel('GET', '/recus/resume');
  static Future<Map<String, dynamic>> noterRapport(String type, String nom) =>
      _appel('POST', '/rapports/log', corps: {'type': type, 'nom': nom});
  static Future<Map<String, dynamic>> rapportAnnuel(String? annee) => rapport(annee);

  static Future<Map<String, dynamic>> ajouterRemise(dynamic etudiantId, num montant, String motif, {String? annee}) =>
      _appel('POST', '/remises${annee == null ? '' : '?annee=$annee'}',
          corps: {'etudiant_id': etudiantId, 'montant': montant, 'motif': motif});
  static Future<Map<String, dynamic>> supprimerRemise(dynamic id) => _appel('DELETE', '/remises/$id');

  static Future<Map<String, dynamic>> blocage(List<dynamic> ids, bool bloque, {String? motif}) =>
      _appel('POST', '/blocage', corps: {'etudiant_ids': ids, 'bloque': bloque, if (motif != null) 'motif': motif});

  static Future<Map<String, dynamic>> relancer({
    List<dynamic>? ids,
    bool tousImpayes = false,
    required List<String> canaux,
    String? message,
    String? annee,
  }) =>
      _appel('POST', '/relances${annee == null ? '' : '?annee=$annee'}', corps: {
        if (ids != null) 'etudiant_ids': ids,
        'tous_impayes': tousImpayes,
        'canaux': canaux,
        if (message != null && message.trim().isNotEmpty) 'message': message.trim(),
      });

  static Future<Map<String, dynamic>> relancesResume() => _appel('GET', '/relances/resume');
  static Future<Map<String, dynamic>> encaissements(String? annee) =>
      _appel('GET', '/encaissements', requete: _q({'annee': annee}));
  static Future<Map<String, dynamic>> verifierVersement(dynamic id, String decision, {String? motif}) =>
      _appel('POST', '/versements/$id/verifier', corps: {'decision': decision, if (motif != null) 'motif': motif});
  static Future<Map<String, dynamic>> journalCaisse(String? annee) =>
      _appel('GET', '/caisse/journal', requete: _q({'annee': annee}));
  static Future<Map<String, dynamic>> creerOperationCaisse(Map<String, dynamic> o) =>
      _appel('POST', '/caisse/operations', corps: o);

  static Future<Map<String, dynamic>> depenses(String? annee) =>
      _appel('GET', '/depenses', requete: _q({'annee': annee}));
  static Future<Map<String, dynamic>> creerDepense(Map<String, dynamic> d) =>
      _appel('POST', '/depenses', corps: d);
  /// Envoie la pièce justificative d'une dépense (PDF ou image) et renvoie son adresse.
  static Future<Map<String, dynamic>> televerserJustificatif(List<int> octets, String nom) async {
    try {
      final token = await ApiService.getToken();
      final req = http.MultipartRequest('POST', Uri.parse('${ApiService.baseUrl}/finances/depenses/justificatif'));
      req.headers['Authorization'] = 'Bearer $token';
      req.files.add(http.MultipartFile.fromBytes('file', octets, filename: nom));
      final r = await http.Response.fromStream(await req.send());
      final d = jsonDecode(utf8.decode(r.bodyBytes));
      final ok = r.statusCode == 200 && d is Map && d['success'] == true;
      return {'success': ok, if (ok) 'url': d['url'], if (!ok) 'message': (d is Map ? d['message'] : null) ?? "Envoi du fichier impossible (${r.statusCode})."};
    } catch (_) {
      return {'success': false, 'message': 'Serveur injoignable.'};
    }
  }
  static Future<Map<String, dynamic>> supprimerDepense(dynamic id) =>
      _appel('DELETE', '/depenses/$id');

  // ── Caisse ──────────────────────────────────────────────────
  static Future<Map<String, dynamic>> droits() => _appel('GET', '/droits');
  static Future<Map<String, dynamic>> caisseJour(String date) =>
      _appel('GET', '/caisse/jour', requete: {'date': date});
  static Future<Map<String, dynamic>> cloturerCaisse(String date, num especesComptees, String note) =>
      _appel('POST', '/caisse/cloture', corps: {'date': date, 'especes_comptees': especesComptees, 'note': note});
  static Future<Map<String, dynamic>> clotures({String? du, String? au}) =>
      _appel('GET', '/caisse/clotures', requete: _q({'du': du, 'au': au}));
  static Future<Map<String, dynamic>> versements({String? du, String? au, String? mode, String? caissier, String? q, String? statut, String? canal}) =>
      _appel('GET', '/versements',
          requete: _q({'du': du, 'au': au, 'mode': mode, 'caissier': caissier, 'q': q, 'statut': statut, 'canal': canal}));

  // ── Étudiant / parent ───────────────────────────────────────
  static Future<Map<String, dynamic>> maSituation() => _appel('GET', '/ma-situation');
  static Future<Map<String, dynamic>> situationEnfant(dynamic etudiantId) =>
      _appel('GET', '/enfant/$etudiantId/situation');
  static Future<Map<String, dynamic>> payer({
    dynamic etudiantId,
    required num montant,
    required String operateur,
    required String telephone,
  }) =>
      _appel('POST', '/payer', corps: {
        if (etudiantId != null) 'etudiant_id': etudiantId,
        'montant': montant,
        'operateur': operateur,
        'telephone': telephone,
      });
  static Future<Map<String, dynamic>> confirmerPaiement(dynamic versementId, String? code) =>
      _appel('POST', '/payer/$versementId/confirmer', corps: {'code': code});
}
