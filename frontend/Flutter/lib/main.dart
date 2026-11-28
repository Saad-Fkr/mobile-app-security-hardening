import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:device_preview/device_preview.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'dart:async';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  runApp(
    DevicePreview(
      enabled: !kReleaseMode, // S'active uniquement en mode debug
      builder: (context) => const MyApp(),
    ),
  );
}

class DetailsOFPage extends StatefulWidget {
  final String numOF;
  final String produitRef;
  final double quantiteTotale; // 👈 Modifié int -> double

  const DetailsOFPage({
    super.key,
    required this.numOF,
    required this.produitRef,
    required this.quantiteTotale,
  });

  @override
  State<DetailsOFPage> createState() => _DetailsOFPageState();
}

class _DetailsOFPageState extends State<DetailsOFPage> {
  // Variables d'état
  late String _statut;
  double _quantiteSaisie = 0.0; // 👈 Modifié int -> double
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    // Initialisation par défaut du statut
    _statut = "EN ATTENTE";
  }

  // Calcul du pourcentage d'avancement
  double get _pourcentage {
    if (widget.quantiteTotale == 0) return 0.0;
    double p = (_quantiteSaisie / widget.quantiteTotale);
    return p > 1.0 ? 1.0 : p; // Plafonné à 100%
  }

  // 🚀 Envoi à l'API ASP.NET / C#
  Future<void> _demarrerProductionAPI(double quantiteAProduire) async {
    // 👈 int -> double
    setState(() => _isLoading = true);

    final url = Uri.parse('https://localhost:44386/api/produit/demarrer');

    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'NumOF': widget.numOF,
          'ReferenceProduit': widget.produitRef,
          'QuantiteVoulue': widget.quantiteTotale, // Total de l'OF
          'QuantiteFabriquee': quantiteAProduire, // Quantité du lot courant
          'Statut': 'E', // Code 'E' pour En cours
          'DateDebut': DateTime.now().toIso8601String(),
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final dynamic responseData = jsonDecode(response.body);

        setState(() {
          // Cumul de la quantité produite
          _quantiteSaisie += quantiteAProduire;

          // Mise à jour du statut selon le total atteint
          if (_quantiteSaisie >= widget.quantiteTotale) {
            _statut = "SOLDÉ";
          } else {
            _statut = "EN COURS DE PRODUCTION";
          }
        });

        if (mounted) {
          String messageSucces = "Production enregistrée et stock mis à jour !";
          if (responseData is Map && responseData.containsKey('message')) {
            messageSucces = responseData['message'];
          }

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(messageSucces),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        String errorMsg = "Erreur serveur : ${response.statusCode}";
        try {
          final errorData = jsonDecode(response.body);
          if (errorData is Map) {
            errorMsg =
                errorData['Message'] ??
                errorData['ExceptionMessage'] ??
                errorMsg;
          }
        } catch (_) {}
        throw Exception(errorMsg);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Erreur lors de l'enregistrement : $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // 💬 Boîte de dialogue dynamique pour la saisie
  void _afficherDialogueDemarrage() {
    // Calcul du reste à produire en double
    double resteAProduire = widget.quantiteTotale - _quantiteSaisie;
    if (resteAProduire < 0) resteAProduire = 0;

    final TextEditingController quantiteController = TextEditingController(
      text: resteAProduire > 0 ? resteAProduire.toString() : '',
    );

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _statut == "EN COURS DE PRODUCTION"
              ? "Déclarer une fabrication"
              : "Lancer la Production",
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _statut == "EN COURS DE PRODUCTION"
                  ? "Saisissez la quantité fabriquée sur ce lot (Reste : $resteAProduire) :"
                  : "Veuillez confirmer ou modifier la quantité à fabriquer (Max : $resteAProduire) :",
            ),
            const SizedBox(height: 15),
            TextField(
              controller: quantiteController,
              // 👈 Autorisant les décimaux sur le clavier virtuel
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              autofocus: true,
              decoration: InputDecoration(
                labelText: "Quantité fabriquée",
                hintText: "Max $resteAProduire",
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.numbers),
                suffixText: "unités",
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Annuler"),
          ),
          ElevatedButton(
            onPressed: () {
              // 1. Remplacement de la virgule par un point (support de 0,2 et 0.2)
              String textInput = quantiteController.text.trim().replaceAll(
                ',',
                '.',
              );

              // 2. Saisie interprétée comme un double
              double? qte = double.tryParse(textInput);

              if (qte != null && qte > 0) {
                if (qte > resteAProduire && resteAProduire > 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        "La quantité ne peut pas dépasser le reste à produire ($resteAProduire).",
                      ),
                      backgroundColor: Colors.orange,
                    ),
                  );
                  return;
                }
                Navigator.pop(dialogContext);
                _demarrerProductionAPI(qte);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text("Veuillez saisir un nombre valide !"),
                    backgroundColor: Colors.orange,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D32),
              foregroundColor: Colors.white,
            ),
            child: const Text("Valider & Enregistrer"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Détails OF N° ${widget.numOF}"),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // 1. CARD HEADER (N° OF + STATUT)
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "ORDRE DE FABRICATION",
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        Text(
                          "N° ${widget.numOF}",
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    // Badge Statut Dynamique
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _statut == "SOLDÉ"
                            ? Colors.green.shade100
                            : _statut == "EN COURS DE PRODUCTION"
                            ? Colors.blue.shade100
                            : Colors.orange.shade100,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _statut,
                        style: TextStyle(
                          color: _statut == "SOLDÉ"
                              ? Colors.green.shade900
                              : _statut == "EN COURS DE PRODUCTION"
                              ? Colors.blue.shade900
                              : Colors.orange.shade900,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 2. CARD INFORMATIONS DE PRODUCTION
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Informations de production",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Colors.grey,
                      ),
                    ),
                    const Divider(height: 20),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.inventory_2,
                          color: Colors.blue,
                        ),
                      ),
                      title: const Text(
                        "Produit / Modèle",
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      subtitle: Text(
                        widget.produitRef,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.tag, color: Colors.green),
                      ),
                      title: const Text(
                        "Quantité totale prévue",
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      subtitle: Text(
                        "${widget.quantiteTotale} unités",
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.purple.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.calendar_today,
                          color: Colors.purple,
                        ),
                      ),
                      title: const Text(
                        "Date de Lancement",
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      subtitle: const Text(
                        "Non spécifiée",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 3. SECTION AVANCEMENT EN TEMPS RÉEL (Si Démarré ou Soldé)
            if (_statut != "EN ATTENTE") ...[
              Card(
                color: Colors.blue.shade50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            "Avancement Global",
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            "${(_pourcentage * 100).toStringAsFixed(1)} %",
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0D47A1),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: _pourcentage,
                        minHeight: 12,
                        backgroundColor: Colors.grey.shade300,
                        color: _pourcentage >= 1.0 ? Colors.green : Colors.blue,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "$_quantiteSaisie / ${widget.quantiteTotale} unités réalisées",
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // 4. BOUTON D'ACTION PRINCIPAL (Disponible tant que non SOLDÉ)
            if (_statut != "SOLDÉ") ...[
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _afficherDialogueDemarrage,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Icon(
                          _statut == "EN COURS DE PRODUCTION"
                              ? Icons.add_circle_outline
                              : Icons.play_arrow,
                        ),
                  label: Text(
                    _isLoading
                        ? "CHARGEMENT..."
                        : (_statut == "EN COURS DE PRODUCTION"
                              ? "DÉCLARER UNE FABRICATION"
                              : "DÉMARRER LA PRODUCTION"),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _statut == "EN COURS DE PRODUCTION"
                        ? const Color(0xFF1565C0)
                        : const Color(0xFF2E7D32),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // 5. BOUTON RETOUR
            SizedBox(
              width: double.infinity,
              height: 45,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  "RETOUR AU MENU",
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // ---- Configuration Device Preview ----
      locale: DevicePreview.locale(context),
      builder: DevicePreview.appBuilder,

      // ---------------------------------------
      debugShowCheckedModeBanner: false,
      home: const LoginPage(), // Lancé au démarrage
    );
  }
}

/// =======================================================
/// LoginPage - CAMI ALUMINIUM
/// Page de connexion (UI uniquement, sans logique backend)
/// =======================================================
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}


class _LoginPageState extends State<LoginPage> {
  // Clé du formulaire pour la validation
  final _formKey = GlobalKey<FormState>();

  // Stockage sécurisé du JWT
  final FlutterSecureStorage _secureStorage =
      const FlutterSecureStorage();

  // Contrôleurs pour récupérer le texte saisi
  final TextEditingController _societeController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  // Gère l'affichage / masquage du mot de passe
  bool _obscurePassword = true;

  // Charte graphique
  static const Color primaryBlue = Color(0xFF0D47A1);
  static const Color backgroundWhite = Colors.white;
  static const Color textBlack = Colors.black87;

  @override
  void dispose() {
    _societeController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundWhite,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
                horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 24),

                    // LOGO
                    Center(
                      child: Image.asset(
                        'assets/LOGO_CAMI.png',
                        height: 100,
                        errorBuilder: (context, error, stackTrace) {
                          return const Icon(
                            Icons.business,
                            size: 100,
                            color: primaryBlue,
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 16),

                    // TITRE
                    const Text(
                      'CAMI ALUMINIUM',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 3.0,
                        color: textBlack,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      'Espace de connexion',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade600,
                        letterSpacing: 1.0,
                      ),
                    ),

                    const SizedBox(height: 40),

                    // CHAMP SOCIÉTÉ
                    TextFormField(
                      controller: _societeController,
                      style: const TextStyle(color: textBlack),
                      decoration: InputDecoration(
                        labelText: 'Société',
                        labelStyle:
                            TextStyle(color: Colors.grey.shade700),
                        prefixIcon: const Icon(
                          Icons.apartment,
                          color: primaryBlue,
                        ),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: primaryBlue,
                            width: 2,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Veuillez saisir le nom de la société';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 20),

                    // CHAMP PASSWORD
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      style: const TextStyle(color: textBlack),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        labelStyle:
                            TextStyle(color: Colors.grey.shade700),
                        prefixIcon: const Icon(
                          Icons.lock_outline,
                          color: primaryBlue,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: Colors.grey.shade600,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: primaryBlue,
                            width: 2,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Veuillez saisir votre mot de passe';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 12),
                    const SizedBox(height: 24),

                    // BOUTON CONNEXION
                    SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryBlue,
                          foregroundColor: Colors.white,
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          if (_formKey.currentState!.validate()) {
                            final String url =
                                'https://localhost:44386/api/auth/login';

                            try {
                              final response = await http.post(
                                Uri.parse(url),
                                headers: {
                                  "Content-Type": "application/json"
                                },
                                body: jsonEncode({
                                  "societe": _societeController.text,
                                  "password": _passwordController.text,
                                }),
                              );

                              if (!context.mounted) return;

                              if (response.statusCode == 200) {
                                final data = jsonDecode(response.body);

                                // Récupération du JWT
                                final String? token =
                                    data['Token']?.toString();

                                if (token == null || token.isEmpty) {
                                  throw Exception(
                                    "Le serveur n'a pas envoyé de JWT."
                                  );
                                }

                                // Stockage sécurisé du JWT
                                await _secureStorage.write(
                                  key: 'jwt_token',
                                  value: token,
                                );

                                if (!context.mounted) return;

                                // Connexion réussie
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      '${data['Message']} (ID: ${data['Id']})',
                                    ),
                                    backgroundColor: Colors.green,
                                  ),
                                );

                                // Redirection vers HomePage
                                Navigator.pushReplacement(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        const HomePage(),
                                  ),
                                );
                              } else {
                                // Erreur d'authentification
                                final errorData =
                                    jsonDecode(response.body);

                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      errorData['message'] ??
                                          'Erreur d\'authentification',
                                    ),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (!context.mounted) return;

                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    "Impossible de joindre le serveur. Vérifie qu'il est démarré sur Visual Studio.",
                                  ),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          }
                        },
                        child: const Text(
                          'Se connecter',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}



class HomePage extends StatelessWidget {
  const HomePage({super.key});

  // Fonction de recherche sécurisée avec JWT
  Future<void> chercherOF(BuildContext context, String numOf) async {
    if (numOf.isEmpty) return;

    final navigator = Navigator.of(context);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (loadingContext) =>
          const Center(child: CircularProgressIndicator()),
    );

    try {
      final String? token = await const FlutterSecureStorage().read(
        key: 'jwt_token',
      );
      print("JWT présent : ${token != null && token.isNotEmpty}");
      print("JWT longueur : ${token?.length ?? 0}");

      if (token == null || token.isEmpty) {
        throw Exception("Session expirée. Veuillez vous reconnecter.");
      }

      final String url =
          'https://localhost:44386/api/of/${numOf.trim()}';

      final response = await http.get(
        Uri.parse(url),
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer $token",
        },
      );

      navigator.pop();

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);

        if (!context.mounted) return;

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) =>
                OFDetailsPage(numOF: numOf.trim(), ofData: data),
          ),
        );
      } else if (response.statusCode == 401) {
        if (!context.mounted) return;

        _afficherResultat(
          context,
          "Session expirée",
          "Votre authentification a échoué. Veuillez vous reconnecter.",
          Colors.orange,
        );
      } else if (response.statusCode == 404) {
        if (!context.mounted) return;

        _afficherResultat(
          context,
          "Introuvable",
          "Cet Ordre de Fabrication n'existe pas dans la base.",
          Colors.orange,
        );
      } else {
        if (!context.mounted) return;

        _afficherResultat(
          context,
          "Erreur Serveur",
          "Code erreur : ${response.statusCode}",
          Colors.red,
        );
      }
    } catch (e) {
      navigator.pop();

      if (!context.mounted) return;

      _afficherResultat(
        context,
        "Erreur de Connexion",
        "Impossible de joindre l'API.\n\nErreur : $e",
        Colors.red,
      );
    }
  }

  // Confirmation et action de déconnexion
  void _confirmerDeconnexion(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: Colors.orange,
              size: 28,
            ),
            SizedBox(width: 10),
            Text("Déconnexion"),
          ],
        ),
        content: const Text(
          "Êtes-vous sûr de vouloir vous déconnecter de l'application ?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(
              "Annuler",
              style: TextStyle(
                color: Colors.grey,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              await const FlutterSecureStorage().delete(
                key: 'jwt_token',
              );

              if (!context.mounted) return;

              Navigator.pop(dialogContext);

              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Déconnexion réussie !"),
                  backgroundColor: Colors.redAccent,
                  duration: Duration(seconds: 2),
                ),
              );

              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(
                  builder: (context) => const LoginPage(),
                ),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text("Se déconnecter"),
          ),
        ],
      ),
    );
  }

  void _afficherResultat(
    BuildContext context,
    String titre,
    String message,
    Color couleur,
  ) {
    showDialog(
      context: context,
      builder: (resultContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Text(
          titre,
          style: TextStyle(
            color: couleur,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(resultContext),
            child: const Text(
              "OK",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _ouvrirSaisieManuelle(BuildContext homeContext) {
    final TextEditingController ofController = TextEditingController();

    showDialog(
      context: homeContext,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Text("Saisie Manuelle de l'OF"),
        content: TextField(
          controller: ofController,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: "Numéro d'OF",
            hintText: "Ex: 230003",
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(
                color: Color(0xFF0D47A1),
                width: 2,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(
              "Annuler",
              style: TextStyle(color: Colors.grey),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              String code = ofController.text;
              Navigator.pop(dialogContext);
              chercherOF(homeContext, code);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text("Rechercher"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryBlue = Color(0xFF0D47A1);
    const Color skyBlue = Color(0xFF0288D1);
    const Color softSkyBlue = Color(0xFFE0F2FE);
    const Color bgGrey = Color(0xFFF8FAFC);

    return Scaffold(
      backgroundColor: bgGrey,
      body: Column(
        children: [
          // HEADER
          Container(
            width: double.infinity,
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 16,
              bottom: 24,
              left: 20,
              right: 20,
            ),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF0A2540),
                  Color(0xFF0D47A1),
                  Color(0xFF0288D1),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(24),
                bottomRight: Radius.circular(24),
              ),
              boxShadow: [
                BoxShadow(
                  color: primaryBlue.withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      "CAMI ALUMINIUM",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                    SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          Icons.circle,
                          size: 8,
                          color: Color(0xFF4ADE80),
                        ),
                        SizedBox(width: 6),
                        Text(
                          "Session Atelier",
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // BOUTON DE DÉCONNEXION
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _confirmerDeconnexion(context),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.power_settings_new_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          SizedBox(width: 6),
                          Text(
                            "Quitter",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // CONTENU PRINCIPAL
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 24.0,
                vertical: 24.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: 10),

                  Container(
                    width: 95,
                    height: 95,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [softSkyBlue, Colors.white],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: primaryBlue.withValues(alpha: 0.08),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.precision_manufacturing_rounded,
                        size: 50,
                        color: primaryBlue,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  const Text(
                    'Suivi de Production',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: primaryBlue,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),

                  Text(
                    "Sélectionnez une action pour continuer",
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 28),

                  // CARTE 1 : SCANNER
                  _buildActionCard(
                    context: context,
                    icon: Icons.qr_code_scanner_rounded,
                    title: 'Scanner un Ordre de Fabrication (OF)',
                    subtitle: 'Lecture rapide via votre caméra',
                    gradient: const LinearGradient(
                      colors: [primaryBlue, skyBlue],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    textColor: Colors.white,
                    iconBgColor: Colors.white.withValues(alpha: 0.2),
                    iconColor: Colors.white,
                    onTap: () async {
                      final String? codeScanne = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const ScannerPage(),
                        ),
                      );

                      if (codeScanne != null && codeScanne.isNotEmpty) {
                        if (!context.mounted) return;
                        chercherOF(context, codeScanne);
                      }
                    },
                  ),

                  const SizedBox(height: 16),

                  // CARTE 2 : SAISIE MANUELLE
                  _buildActionCard(
                    context: context,
                    icon: Icons.keyboard_rounded,
                    title: "Saisir un numéro d'OF manuellement",
                    subtitle: "Entrée directe au clavier",
                    backgroundColor: Colors.white,
                    borderColor: skyBlue.withValues(alpha: 0.3),
                    textColor: primaryBlue,
                    iconBgColor: softSkyBlue,
                    iconColor: skyBlue,
                    onTap: () => _ouvrirSaisieManuelle(context),
                  ),

                  const SizedBox(height: 16),

                  // CARTE 3 : STOCK
                  _buildActionCard(
                    context: context,
                    icon: Icons.inventory_2_rounded,
                    title: "Consulter le stock",
                    subtitle: "Vérifier la disponibilité des pièces",
                    backgroundColor: Colors.white,
                    borderColor: primaryBlue.withValues(alpha: 0.12),
                    textColor: primaryBlue,
                    iconBgColor: const Color(0xFFE0F7FA),
                    iconColor: const Color(0xFF00838F),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              const ConsultationStockPage(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    LinearGradient? gradient,
    Color? backgroundColor,
    Color? borderColor,
    required Color textColor,
    required Color iconBgColor,
    required Color iconColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        gradient: gradient,
        borderRadius: BorderRadius.circular(18),
        border: borderColor != null
            ? Border.all(color: borderColor, width: 1.5)
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 18.0,
              vertical: 16.0,
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: iconBgColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: iconColor, size: 26),
                ),
                const SizedBox(width: 16),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: textColor == Colors.white
                              ? Colors.white.withValues(alpha: 0.85)
                              : Colors.grey.shade600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),

                Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: textColor == Colors.white
                      ? Colors.white70
                      : Colors.grey.shade400,
                  size: 16,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


class ConsultationStockPage extends StatefulWidget {
  final String? initialReference;

  const ConsultationStockPage({
    super.key,
    this.initialReference,
  });

  @override
  State<ConsultationStockPage> createState() =>
      _ConsultationStockPageState();
}
class _ConsultationStockPageState extends State<ConsultationStockPage> {
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = false;
  bool _hasSearched = false;
  Map<String, dynamic>? _produitData;
  Map<String, dynamic>? _stockData;
  String? _errorMessage;

  // Adresse de l'API Backend
  final String _baseUrl = 'https://localhost:44386/api/produit';

  // Stockage sécurisé du JWT
  final FlutterSecureStorage _secureStorage =
      const FlutterSecureStorage();

  @override
  void initState() {
    super.initState();

    if (widget.initialReference != null &&
        widget.initialReference!.trim().isNotEmpty) {
      _searchController.text = widget.initialReference!.trim();
      _chargerInformations(widget.initialReference!.trim());
    }
  }

  // Libellés et couleurs des statuts
  String _getStatutLibelle(String? statut) {
    switch (statut?.toUpperCase()) {
      case 'A':
        return 'En attente (A)';
      case 'S':
        return 'Soldé (S)';
      case 'E':
        return 'En cours (E)';
      default:
        return 'En attente (A)';
    }
  }

  Color _getStatutColor(String? statut) {
    switch (statut?.toUpperCase()) {
      case 'A':
        return Colors.orange;
      case 'S':
        return Colors.green;
      case 'E':
        return Colors.blue;
      default:
        return Colors.orange;
    }
  }

  // Déclencher le scanner
  Future<void> _scannerCodeBarre() async {
    final codeScanne = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => const ScannerVuePage(),
      ),
    );

    if (codeScanne != null && codeScanne.trim().isNotEmpty) {
      _searchController.text = codeScanne.trim();
      _chargerInformations(codeScanne.trim());
    }
  }

  // Appel API avec authentification JWT
  Future<void> _chargerInformations(String query) async {
    final trimmedQuery = query.trim();

    if (trimmedQuery.isEmpty) return;

    setState(() {
      _isLoading = true;
      _hasSearched = true;
      _errorMessage = null;
    });

    try {
      // 1. Récupération du JWT
      final String? token = await _secureStorage.read(
        key: 'jwt_token',
      );

      if (token == null || token.isEmpty) {
        throw Exception(
          "Session expirée. Veuillez vous reconnecter.",
        );
      }

      // 2. Récupération des informations du produit
      final responseOF = await http.get(
        Uri.parse('$_baseUrl/$trimmedQuery'),
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer $token",
        },
      );

      if (responseOF.statusCode == 401) {
        throw Exception(
          "Session expirée. Veuillez vous reconnecter.",
        );
      }

      if (responseOF.statusCode == 200) {
        final dynamic dataOF = jsonDecode(responseOF.body);

        final refProduit =
            (dataOF != null && dataOF['referenceProduit'] != null)
                ? dataOF['referenceProduit'].toString().trim()
                : '';

        if (refProduit.isNotEmpty) {
          Map<String, dynamic>? stockResult;

          // 3. Récupération du stock avec le même JWT
          final responseStock = await http.get(
            Uri.parse('$_baseUrl/stock/$refProduit'),
            headers: {
              "Content-Type": "application/json",
              "Authorization": "Bearer $token",
            },
          );

          if (responseStock.statusCode == 401) {
            throw Exception(
              "Session expirée. Veuillez vous reconnecter.",
            );
          }

          if (responseStock.statusCode == 200) {
            stockResult = jsonDecode(responseStock.body);
          }

          if (mounted) {
            setState(() {
              _produitData = dataOF;
              _stockData = stockResult;
              _errorMessage = null;
              _isLoading = false;
            });
          }
        } else {
          if (mounted) {
            setState(() {
              _produitData = null;
              _stockData = null;
              _errorMessage =
                  "Code introuvable : Aucun produit trouvé pour '$trimmedQuery'.";
              _isLoading = false;
            });
          }
        }
      } else {
        if (mounted) {
          setState(() {
            _produitData = null;
            _stockData = null;
            _errorMessage =
                "Code introuvable : Aucun produit trouvé pour '$trimmedQuery'.";
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _produitData = null;
          _stockData = null;
          _errorMessage = "Erreur de connexion au serveur : $e";
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Consultation du Stock"),
        backgroundColor: Colors.teal.shade700,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // Champ de recherche
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (val) => _chargerInformations(val),
              onChanged: (val) {
                if (val.trim().isEmpty) {
                  setState(() {
                    _hasSearched = false;
                    _produitData = null;
                    _stockData = null;
                    _errorMessage = null;
                  });
                } else {
                  _chargerInformations(val);
                }
              },
              decoration: InputDecoration(
                hintText: "Saisir ou filtrer par N° d'OF / Référence...",
                prefixIcon: const Icon(Icons.search),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_searchController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _hasSearched = false;
                            _produitData = null;
                            _stockData = null;
                            _errorMessage = null;
                          });
                        },
                      ),
                    IconButton(
                      icon: const Icon(
                        Icons.qr_code_scanner,
                        color: Colors.teal,
                      ),
                      tooltip: 'Scanner un code-barres',
                      onPressed: _scannerCodeBarre,
                    ),
                  ],
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                filled: true,
                fillColor: Colors.grey[100],
              ),
            ),

            const SizedBox(height: 16),

            // Chargement
            if (_isLoading)
              const Expanded(
                child: Center(
                  child: CircularProgressIndicator(),
                ),
              ),

            // Message d'erreur
            if (!_isLoading && _errorMessage != null)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.search_off,
                        size: 60,
                        color: Colors.grey.shade400,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),

            // Affichage des résultats
            if (!_isLoading &&
                _produitData != null &&
                _errorMessage == null)
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      // Card OF / Produit
                      Card(
                        elevation: 3,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    "OF : ${_produitData!['numOF'] ?? _searchController.text}",
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.teal.shade800,
                                    ),
                                  ),
                                  Chip(
                                    label: Text(
                                      _getStatutLibelle(
                                        _produitData!['statut'],
                                      ),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    backgroundColor: _getStatutColor(
                                      _produitData!['statut'],
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(),
                              _buildDetailRow(
                                "Référence Produit :",
                                _produitData!['referenceProduit'] ?? '-',
                              ),
                              _buildDetailRow(
                                "Quantité Prévue :",
                                "${_produitData!['quantitePrevue'] ?? 0} U",
                              ),
                              _buildDetailRow(
                                "Quantité Réalisée :",
                                "${_produitData!['quantiteRealisee'] ?? 0} U",
                              ),
                              _buildDetailRow(
                                "Date Lancement :",
                                _produitData!['dateLancement'] ?? '-',
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 15),

                      // Card Stock
                      Card(
                        color: Colors.teal.shade50,
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.warehouse,
                                    color: Colors.teal,
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    "Stock Physique (Dépôt 001) :",
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                "${_stockData?['stockPhysique'] ?? 0} U",
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.teal.shade900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Message initial
            if (!_isLoading &&
                !_hasSearched &&
                _produitData == null &&
                _errorMessage == null)
              const Expanded(
                child: Center(
                  child: Text(
                    "Scannez un code ou recherchez une référence...",
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.grey,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}


// ==================== NOUVEL ÉCRAN : DÉTAILS DE L'OF (BIEN DEHORS DE HOMEPAGE) ====================
// ==================== NOUVEL ÉCRAN : DÉTAILS DE L'OF ====================
// ==================== NOUVEL ÉCRAN : DÉTAILS DE L'OF ====================
class OFDetailsPage extends StatefulWidget {
  final String numOF;
  final Map<String, dynamic> ofData;

  const OFDetailsPage({super.key, required this.numOF, required this.ofData});

  @override
  State<OFDetailsPage> createState() => _OFDetailsPageState();
}

class _OFDetailsPageState extends State<OFDetailsPage> {
  late String _statut;
  late double _quantiteTotale; // 👈 Modifié int -> double
  double _quantiteSaisie = 0.0; // 👈 Modifié int -> double
  bool _isLoading = false;

  // 🔒 L'OF est terminé UNIQUEMENT si la quantité saisie a atteint le total prévu
  bool get _estTermine =>
      _quantiteTotale > 0 && _quantiteSaisie >= _quantiteTotale;

  num _getMapNum(Map<dynamic, dynamic>? map, List<String> keys) {
    if (map == null) return 0;
    for (String k in keys) {
      if (map.containsKey(k) && map[k] != null) {
        dynamic val = map[k];
        if (val is num) return val;
        String cleanStr = val.toString().replaceAll(',', '.').trim();
        num? parsed = num.tryParse(cleanStr);
        if (parsed != null) return parsed;
      }
      for (var entry in map.entries) {
        if (entry.key.toString().toLowerCase() == k.toLowerCase() &&
            entry.value != null) {
          dynamic val = entry.value;
          if (val is num) return val;
          String cleanStr = val.toString().replaceAll(',', '.').trim();
          num? parsed = num.tryParse(cleanStr);
          if (parsed != null) return parsed;
        }
      }
    }
    return 0;
  }

  @override
  void initState() {
    super.initState();
    _initialiserDonnees(widget.ofData);
    _chargerDetailsAPI();
  }

  void _initialiserDonnees(Map<dynamic, dynamic>? data) {
    // 1. Quantité Totale Prévue (ex: 10.5)
    num qteTotale = _getMapNum(data, [
      'quantitePrevue',
      'QuantitePrevue',
      'PRCTCOMPPF',
      'PRCNQTECDE',
      'PRCNQTELAN',
      'QteLancee',
      'QuantiteTotale',
    ]);
    _quantiteTotale = qteTotale.toDouble(); // 👈 Modifié round() -> toDouble()

    // 2. Quantité Réalisée (ex: 0.0 ou 6.5)
    num qteDejaFaite = _getMapNum(data, [
      'quantiteRealisee',
      'QuantiteRealisee',
      'PRCNQTEPRO',
      'QuantiteFabriquee',
    ]);
    _quantiteSaisie = qteDejaFaite
        .toDouble(); // 👈 Modifié round() -> toDouble()

    // 3. Statut basé EXCLUSIVEMENT sur la quantité
    if (_quantiteTotale > 0 && _quantiteSaisie >= _quantiteTotale) {
      _statut = "SATURÉ";
    } else if (_quantiteSaisie > 0) {
      _statut = "EN COURS DE PRODUCTION";
    } else {
      _statut = "EN ATTENTE";
    }
  }

  Future<void> _chargerDetailsAPI() async {
  try {
    // Récupérer le JWT stocké après la connexion
    final String? token = await const FlutterSecureStorage().read(
      key: 'jwt_token',
    );

    if (token == null || token.isEmpty) {
      return;
    }

    final url = Uri.parse(
      'https://localhost:44386/api/produit/${widget.numOF}',
    );

    final response = await http.get(
      url,
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      },
    );

    if (response.statusCode == 200) {
      final dynamic data = jsonDecode(response.body);

      if (mounted && data is Map) {
        setState(() {
          _initialiserDonnees(data);
        });
      }
    }
   } catch (e) {
    print("Erreur chargement détails OF : $e");
   }
 }

  double get _pourcentage {
    if (_quantiteTotale == 0) return 0.0;
    double p = (_quantiteSaisie / _quantiteTotale);
    return p > 1.0 ? 1.0 : p;
  }

  
Future<void> _demarrerProductionAPI(double quantiteAProduire) async {
  setState(() => _isLoading = true);

  final url = Uri.parse(
    'https://localhost:44386/api/produit/demarrer',
  );

  try {
    // Récupération du JWT
    final String? token = await const FlutterSecureStorage().read(
      key: 'jwt_token',
    );

    if (token == null || token.isEmpty) {
      throw Exception("Session expirée. Veuillez vous reconnecter.");
    }

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'NumOF': widget.numOF,
        'ReferenceProduit':
            widget.ofData['Produit'] ?? widget.ofData['PRCTCODEPF'] ?? '',
        'QuantiteVoulue': _quantiteTotale,
        'QuantiteFabriquee': quantiteAProduire,
        'Statut': 'E',
        'DateDebut':
            "${DateTime.now().year}${DateTime.now().month.toString().padLeft(2, '0')}${DateTime.now().day.toString().padLeft(2, '0')}",
      }),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      final dynamic responseData = jsonDecode(response.body);

      String messageServ = "Production enregistrée !";
      bool success = true;

      if (responseData is Map) {
        if (responseData.containsKey('message')) {
          messageServ = responseData['message'].toString();
        }
        if (responseData.containsKey('success')) {
          success = responseData['success'] == true;
        }

        num qteRealiseeServeur = _getMapNum(responseData, [
          'quantiteRealisee',
        ]);

        if (qteRealiseeServeur > 0 ||
            responseData.containsKey('quantiteRealisee')) {
          _quantiteSaisie = qteRealiseeServeur.toDouble();
        } else {
          _quantiteSaisie += quantiteAProduire;
        }
      } else {
        _quantiteSaisie += quantiteAProduire;
      }

      // Mise à jour du statut après l'enregistrement
      if (_quantiteSaisie >= _quantiteTotale) {
        _statut = "SATURÉ";
      } else {
        _statut = "EN COURS DE PRODUCTION";
      }

      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(messageServ),
            backgroundColor: success ? Colors.green : Colors.orange,
          ),
        );
      }
    } else if (response.statusCode == 401) {
      throw Exception("Session expirée. Veuillez vous reconnecter.");
    } else {
      throw Exception("Erreur serveur : ${response.statusCode}");
    }
  } catch (e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Erreur lors de l'enregistrement : $e"),
          backgroundColor: Colors.red,
        ),
      );
    }
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
 }


  // 💬 Boîte de dialogue dynamique pour la saisie
  void _afficherDialogueDemarrage() {
    double resteAProduire = _quantiteTotale - _quantiteSaisie;
    if (resteAProduire < 0) resteAProduire = 0;

    final TextEditingController quantiteController = TextEditingController(
      text: resteAProduire > 0 ? resteAProduire.toString() : '',
    );

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _statut == "EN COURS DE PRODUCTION"
              ? "Déclarer une fabrication"
              : "Lancer la Production",
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _statut == "EN COURS DE PRODUCTION"
                  ? "Saisissez la quantité fabriquée sur ce lot (Reste : $resteAProduire) :"
                  : "Veuillez confirmer ou modifier la quantité à fabriquer (Max : $resteAProduire) :",
            ),
            const SizedBox(height: 15),
            TextField(
              controller: quantiteController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              autofocus: true,
              decoration: InputDecoration(
                labelText: "Quantité fabriquée",
                hintText: "Max $resteAProduire",
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.numbers),
                suffixText: "unités",
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Annuler"),
          ),
          ElevatedButton(
            onPressed: () {
              String textInput = quantiteController.text.trim().replaceAll(
                ',',
                '.',
              );

              double? qte = double.tryParse(textInput);

              if (qte != null && qte > 0) {
                if (qte > resteAProduire && resteAProduire > 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        "La quantité ne peut pas dépasser le reste à produire ($resteAProduire).",
                      ),
                      backgroundColor: Colors.orange,
                    ),
                  );
                  return;
                }
                Navigator.pop(dialogContext);
                _demarrerProductionAPI(qte);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text("Veuillez saisir un nombre valide !"),
                    backgroundColor: Colors.orange,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D32),
              foregroundColor: Colors.white,
            ),
            child: const Text("Valider & Enregistrer"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String produit =
        widget.ofData['Produit'] ??
        widget.ofData['PRCTCODEPF'] ??
        widget.ofData['referenceProduit'] ??
        'Produit inconnu';
    final String dateLancement =
        widget.ofData['DateLancement']?.toString() ??
        widget.ofData['dateLancement']?.toString() ??
        'Non spécifiée';

    return Scaffold(
      appBar: AppBar(
        title: Text("Détails OF N° ${widget.numOF}"),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // HEADER CARD
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "ORDRE DE FABRICATION",
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        Text(
                          "N° ${widget.numOF}",
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _estTermine
                            ? Colors.green.shade100
                            : _statut == "EN COURS DE PRODUCTION"
                            ? Colors.blue.shade100
                            : Colors.orange.shade100,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _statut,
                        style: TextStyle(
                          color: _estTermine
                              ? Colors.green.shade900
                              : _statut == "EN COURS DE PRODUCTION"
                              ? Colors.blue.shade900
                              : Colors.orange.shade900,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // INFORMATIONS DE PRODUCTION CARD
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Informations de production",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Colors.grey,
                      ),
                    ),
                    const Divider(height: 20),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.inventory_2,
                          color: Colors.blue,
                        ),
                      ),
                      title: const Text(
                        "Produit / Modèle",
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      subtitle: Text(
                        produit,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.tag, color: Colors.green),
                      ),
                      title: const Text(
                        "Quantité totale prévue",
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      subtitle: Text(
                        "$_quantiteTotale unités",
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.purple.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.calendar_today,
                          color: Colors.purple,
                        ),
                      ),
                      title: const Text(
                        "Date de Lancement",
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      subtitle: Text(
                        dateLancement,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // BARRE DE PROGRESSION
            if (_statut != "EN ATTENTE") ...[
              Card(
                color: Colors.blue.shade50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            "Avancement Global",
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            "${(_pourcentage * 100).toStringAsFixed(1)} %",
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0D47A1),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: _pourcentage,
                        minHeight: 12,
                        backgroundColor: Colors.grey.shade300,
                        color: _pourcentage >= 1.0 ? Colors.green : Colors.blue,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "$_quantiteSaisie / $_quantiteTotale unités réalisées",
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // BOUTON D'ACTION
            if (!_estTermine) ...[
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _afficherDialogueDemarrage,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Icon(
                          _statut == "EN COURS DE PRODUCTION"
                              ? Icons.add_circle_outline
                              : Icons.play_arrow,
                        ),
                  label: Text(
                    _isLoading
                        ? "CHARGEMENT..."
                        : (_statut == "EN COURS DE PRODUCTION"
                              ? "DÉCLARER UNE FABRICATION"
                              : "DÉMARRER LA PRODUCTION"),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _statut == "EN COURS DE PRODUCTION"
                        ? const Color(0xFF1565C0)
                        : const Color(0xFF2E7D32),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // BOUTON RETOUR
            SizedBox(
              width: double.infinity,
              height: 45,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  "RETOUR AU MENU",
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key});

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  final MobileScannerController cameraController = MobileScannerController();
  bool _hasScanned = false;

  @override
  void dispose() {
    cameraController.dispose(); // Libère la caméra
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scanner le code-barres'),
        backgroundColor: const Color(0xFF0D47A1),
        actions: [
          IconButton(
            color: Colors.white,
            icon: ValueListenableBuilder<MobileScannerState>(
              valueListenable: cameraController,
              builder: (context, state, child) {
                if (!state.isInitialized) {
                  return const Icon(Icons.flash_off, color: Colors.grey);
                }
                switch (state.torchState) {
                  case TorchState.off:
                    return const Icon(Icons.flash_off, color: Colors.grey);
                  case TorchState.on:
                    return const Icon(Icons.flash_on, color: Colors.yellow);
                  case TorchState.auto:
                    return const Icon(Icons.flash_auto, color: Colors.blue);
                  case TorchState.unavailable:
                    return const Icon(Icons.flash_off, color: Colors.red);
                }
              },
            ),
            onPressed: () => cameraController.toggleTorch(),
          ),

          //  Bouton Rotation Caméra (Version Récente MobileScanner)
          IconButton(
            color: Colors.white,
            icon: ValueListenableBuilder<MobileScannerState>(
              valueListenable: cameraController,
              builder: (context, state, child) {
                if (!state.isInitialized) {
                  return const Icon(Icons.camera_front);
                }
                switch (state.cameraDirection) {
                  case CameraFacing.front:
                    return const Icon(Icons.camera_front);
                  case CameraFacing.back:
                    return const Icon(Icons.camera_rear);
                  case CameraFacing.external:
                    return const Icon(Icons.camera);
                  case CameraFacing.unknown:
                    return const Icon(Icons.no_photography);
                }
              },
            ),
            onPressed: () => cameraController.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: cameraController,
            onDetect: (capture) {
              if (_hasScanned) return;

              final List<Barcode> barcodes = capture.barcodes;
              for (final barcode in barcodes) {
                if (barcode.rawValue != null) {
                  setState(() {
                    _hasScanned = true;
                  });

                  String codeDetecte = barcode.rawValue!;
                  Navigator.pop(
                    context,
                    codeDetecte,
                  ); // Retourne le code à la HomePage
                  break;
                }
              }
            },
          ),
          Center(
            child: Container(
              width: 280,
              height: 150,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.green, width: 3),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Text(
              "Placez le code-barres de l'OF dans le cadre",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
                backgroundColor: Colors.black54,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ProduitConsultationPage extends StatefulWidget {
  final String? initialReference;

  const ProduitConsultationPage({super.key, this.initialReference});

  @override
  State<ProduitConsultationPage> createState() =>
      _ProduitConsultationPageState();
}

class _ProduitConsultationPageState extends State<ProduitConsultationPage> {
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = false;
  bool _hasSearched = false;
  Map<String, dynamic>? _produitData;
  Map<String, dynamic>? _stockData;
  String? _errorMessage;

  // 🌐 Adresse de votre API
  final String _baseUrl = 'https://localhost:44386/api/produit';

  @override
  void initState() {
    super.initState();
    // 🚀 Lancement automatique si une référence initiale est transmise
    if (widget.initialReference != null &&
        widget.initialReference!.trim().isNotEmpty) {
      _searchController.text = widget.initialReference!.trim();
      _chargerInformations(widget.initialReference!.trim());
    }
  }

  // 🏷️ Gestion dynamique des statuts A, S, E
  String _getStatutLibelle(String? statut) {
    switch (statut?.toUpperCase()) {
      case 'A':
        return 'En attente (A)';
      case 'S':
        return 'Soldé (S)';
      case 'E':
        return 'En cours (E)';
      default:
        return 'En attente (A)';
    }
  }

  Color _getStatutColor(String? statut) {
    switch (statut?.toUpperCase()) {
      case 'A':
        return Colors.orange;
      case 'S':
        return Colors.green;
      case 'E':
        return Colors.blue;
      default:
        return Colors.orange;
    }
  }

  // 📷 Déclenchement du scanner
  Future<void> _scannerCodeBarre() async {
    final codeScanne = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const ScannerVuePage()),
    );

    if (codeScanne != null && codeScanne.trim().isNotEmpty) {
      _searchController.text = codeScanne.trim();
      _chargerInformations(codeScanne.trim());
    }
  }

  // 📥 Requête HTTP backend
  Future<void> _chargerInformations(String query) async {
    if (query.trim().isEmpty) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _hasSearched = true;
      _errorMessage = null;
      _produitData = null;
      _stockData = null;
    });

    try {
      // 1. Récupération des infos OF / Produit
      final responseOF = await http.get(
        Uri.parse('$_baseUrl/${query.trim()}'),
        headers: {"Content-Type": "application/json"},
      );

      if (responseOF.statusCode == 200) {
        final dataOF = jsonDecode(responseOF.body);

        // 2. Récupération du Stock Physique associé
        Map<String, dynamic>? stockResult;
        final refProduit = dataOF['referenceProduit'] ?? query.trim();

        final responseStock = await http.get(
          Uri.parse('$_baseUrl/stock/${refProduit.toString().trim()}'),
          headers: {"Content-Type": "application/json"},
        );

        if (responseStock.statusCode == 200) {
          stockResult = jsonDecode(responseStock.body);
        }

        if (mounted) {
          setState(() {
            _produitData = dataOF;
            _stockData = stockResult;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _errorMessage = "Aucun produit ou OF trouvé pour '$query'.";
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = "Erreur de connexion au serveur : $e";
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Consultation Produit"),
        backgroundColor: Colors.teal.shade700,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // 🔎 Champ de Recherche + Bouton Scanner
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (val) => _chargerInformations(val),
              decoration: InputDecoration(
                hintText: "Saisir N° d'OF / Référence...",
                prefixIcon: const Icon(Icons.search),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_searchController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _hasSearched = false;
                            _produitData = null;
                            _stockData = null;
                            _errorMessage = null;
                          });
                        },
                      ),
                    IconButton(
                      icon: const Icon(
                        Icons.qr_code_scanner,
                        color: Colors.teal,
                      ),
                      tooltip: 'Scanner un code-barres',
                      onPressed: _scannerCodeBarre,
                    ),
                  ],
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                filled: true,
                fillColor: Colors.grey[100],
              ),
            ),
            const SizedBox(height: 16),

            // ⏳ Chargement
            if (_isLoading)
              const Expanded(child: Center(child: CircularProgressIndicator())),

            // ⚠️ Message d'erreur
            if (!_isLoading && _errorMessage != null)
              Expanded(
                child: Center(
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(color: Colors.red, fontSize: 16),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),

            // 📊 Affichage des données du Produit / OF et du Stock
            if (!_isLoading && _produitData != null)
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      // Carte Caractéristiques
                      Card(
                        elevation: 3,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    "OF : ${_produitData!['numOF'] ?? _searchController.text}",
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.teal.shade800,
                                    ),
                                  ),
                                  Chip(
                                    label: Text(
                                      _getStatutLibelle(
                                        _produitData!['statut'],
                                      ),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    backgroundColor: _getStatutColor(
                                      _produitData!['statut'],
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(),
                              _buildDetailRow(
                                "Référence Produit :",
                                _produitData!['referenceProduit'] ?? '-',
                              ),
                              _buildDetailRow(
                                "Quantité Prévue :",
                                "${_produitData!['quantitePrevue'] ?? 0} U",
                              ),
                              _buildDetailRow(
                                "Quantité Réalisée :",
                                "${_produitData!['quantiteRealisee'] ?? 0} U",
                              ),
                              _buildDetailRow(
                                "Date Lancement :",
                                _produitData!['dateLancement'] ?? '-',
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 15),

                      // Carte Stock Physique
                      Card(
                        color: Colors.teal.shade50,
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.warehouse, color: Colors.teal),
                                  SizedBox(width: 10),
                                  Text(
                                    "Stock Physique (Dépôt 001) :",
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                "${_stockData?['stockPhysique'] ?? 0} U",
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.teal.shade900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // ℹ️ État initial avant recherche
            if (!_isLoading && !_hasSearched && _produitData == null)
              const Expanded(
                child: Center(
                  child: Text(
                    "Scannez un code ou recherchez une référence...",
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.grey,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

// 📷 Écran du Scanner intégré
class ScannerVuePage extends StatelessWidget {
  const ScannerVuePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Scanner un code"),
        backgroundColor: Colors.teal.shade700,
        foregroundColor: Colors.white,
      ),
      body: MobileScanner(
        onDetect: (capture) {
          final List<Barcode> barcodes = capture.barcodes;
          for (final barcode in barcodes) {
            if (barcode.rawValue != null && barcode.rawValue!.isNotEmpty) {
              Navigator.pop(context, barcode.rawValue);
              break;
            }
          }
        },
      ),
    );
  }
}
