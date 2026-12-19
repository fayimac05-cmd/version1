enum AdminRole {
  superAdmin,
  scolarite,
  examens,
  secretariat,
  communication,
  cycleDirecteur,
  cantiniere,
  // ── Espace Finance (séparé) ──
  responsableFinance,
  caissier,
  comptable,
}

extension AdminRoleExtension on AdminRole {
  /// Vrai pour les rôles qui ont leur propre espace Finance.
  bool get estFinance =>
      this == AdminRole.responsableFinance ||
      this == AdminRole.caissier ||
      this == AdminRole.comptable;

  String get label {
    switch (this) {
      case AdminRole.superAdmin:
        return 'Super Administrateur';
      case AdminRole.scolarite:
        return 'Resp. Scolarité & Pédagogie';
      case AdminRole.examens:
        return 'Resp. Examens & Notes';
      case AdminRole.secretariat:
        return 'Secrétariat & Inscriptions';
      case AdminRole.communication:
        return 'Chargé Communication & BDE';
      case AdminRole.cycleDirecteur:
        return 'Directeur de Cycle';
      case AdminRole.cantiniere:
        return 'Cantinière';
      case AdminRole.responsableFinance:
        return 'Responsable Finance';
      case AdminRole.caissier:
        return 'Caissier(ère)';
      case AdminRole.comptable:
        return 'Comptable';
    }
  }

  String get code {
    switch (this) {
      case AdminRole.superAdmin:
        return 'super_admin';
      case AdminRole.scolarite:
        return 'scolarite';
      case AdminRole.examens:
        return 'examens';
      case AdminRole.secretariat:
        return 'secretariat';
      case AdminRole.communication:
        return 'communication';
      case AdminRole.cycleDirecteur:
        return 'cycle';
      case AdminRole.cantiniere:
        return 'cantiniere';
      case AdminRole.responsableFinance:
        return 'resp_finance';
      case AdminRole.caissier:
        return 'caissier';
      case AdminRole.comptable:
        return 'comptable';
    }
  }

  static AdminRole fromCode(String? code) {
    switch (code?.toLowerCase().trim().replaceAll(RegExp(r'[\s-]+'), '_')) {
      case 'scolarite':
      case 'academic':
        return AdminRole.scolarite;
      case 'examens':
      case 'notes':
        return AdminRole.examens;
      case 'secretariat':
        return AdminRole.secretariat;
      case 'communication':
      case 'bde':
        return AdminRole.communication;
      case 'cycle':
      case 'directeur_cycle':
        return AdminRole.cycleDirecteur;
      case 'cantiniere':
      case 'cantine':
        return AdminRole.cantiniere;
      case 'resp_finance':
      case 'responsable_finance':
      case 'finance':
        return AdminRole.responsableFinance;
      case 'caissier':
      case 'caissiere':
      case 'caisse':
        return AdminRole.caissier;
      case 'comptable':
      case 'comptabilite':
        return AdminRole.comptable;
      case 'super_admin':
      case 'superadmin':
      default:
        return AdminRole.superAdmin;
    }
  }
}
