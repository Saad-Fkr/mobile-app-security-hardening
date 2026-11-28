# De la création de l’application à sa sécurisation

## Mon parcours sur le projet

J’ai développé l’application mobile et son API, puis j’ai pris le temps d’examiner leur sécurité. Une fois les principales fonctionnalités en place, j’ai testé les échanges entre Flutter et le backend pour repérer les points faibles, en particulier autour de l’authentification et de l’accès aux données.

Ce travail m’a amené à revoir la manière dont le JWT est récupéré, transmis et contrôlé. J’ai ensuite modifié le code pour mieux protéger les appels concernés et gérer les sessions expirées. Ce rapport présente les constats et les corrections documentés dans le code et nos échanges, sans inclure de noms d’entreprise ni de données internes.

## 1. Développement de l’application

Le projet comprend une application Flutter et une API ASP.NET. L’application interroge l’API pour consulter des informations de produits et de stock. Ces appels doivent être réservés aux utilisateurs authentifiés et s’appuyer sur le JWT délivré lors de la connexion.

## 2. Tests et points faibles repérés

### Le jeton n’était pas transmis à tous les appels

En examinant le flux de consultation, j’ai constaté que l’appel concernant le produit envoyait le JWT, mais que l’appel suivant, destiné à consulter le stock, ne le transmettait pas.

Cette différence pouvait empêcher un utilisateur authentifié de consulter le stock si l’API exigeait un jeton. Si l’API n’effectuait pas elle-même ce contrôle, les données auraient pu être accessibles sans autorisation suffisante. Le risque dépend donc aussi de la protection effective du backend.

### La gestion du jeton et de la session était incomplète

Le code initial utilisait une variable `token`, sans montrer comment le jeton était récupéré ni comment l’application réagissait s’il était absent ou expiré. Ce flux devait être clarifié pour éviter d’envoyer des requêtes sans authentification valide et pour informer l’utilisateur lorsque sa session avait expiré.

### La protection du backend devait être vérifiée

Une vérification dans l’application mobile ne suffit pas à protéger une API : un utilisateur peut appeler directement le serveur. Il fallait donc aussi vérifier que le contrôleur ASP.NET refusait les requêtes sans JWT valide.

### Des réglages de développement demandaient une vérification avant production

Le code Flutter examiné utilisait une adresse locale de développement pour l’API. Le `Web.config` local avait également le mode debug activé, même si une transformation Release prévoyait de le désactiver. Ces réglages devaient être contrôlés avant un déploiement réel.

## 3. Corrections apportées

### Envoi du JWT dans les deux appels

J’ai modifié le code Flutter pour transmettre le même JWT aux appels de consultation du produit et du stock, dans l’en-tête d’autorisation Bearer.

### Stockage et contrôle du JWT

J’ai ajouté la récupération du jeton avec `FlutterSecureStorage` et un contrôle avant l’appel à l’API. Si aucun jeton n’est disponible, l’application indique que la session a expiré. Elle traite également une réponse HTTP 401 comme une session à renouveler.

### Préparation de la configuration de production

J’ai repéré l’adresse locale utilisée pendant le développement et vérifié qu’une transformation Release désactivait le mode debug. La séparation des adresses par environnement et l’application effective de la configuration Release doivent encore être confirmées sur le déploiement cible.

### Prévention des ajouts accidentels dans Git

J’ai corrigé le nom du fichier d’exclusion racine : `.gitignore.txt` est devenu `.gitignore`, afin que Git applique bien les règles prévues pour les fichiers générés et les sauvegardes.

## 4. État des vérifications

Les changements Flutter apparaissent dans le code partagé, mais je n’ai pas retrouvé de résultat de test de bout en bout confirmant le fonctionnement avec un jeton valide, absent ou expiré.

La protection du contrôleur côté ASP.NET était indiquée comme l’étape suivante dans la conversation. Je ne peux donc pas la présenter comme une correction terminée sans confirmation supplémentaire. Avant de considérer l’application entièrement sécurisée, il reste à vérifier qu’un appel direct à l’API sans JWT est refusé et qu’un jeton valide est accepté.

L’analyseur Dart avait aussi signalé que la classe `ConsultationStockPage` n’était pas reconnue. La déclaration du widget a été réintroduite dans le code partagé, mais le résultat final d’une nouvelle analyse n’est pas documenté. Des avertissements `print` ont également été relevés; ils concernent la journalisation et ne constituent pas à eux seuls une faille.

Je n’attribue pas de niveaux de gravité chiffrés dans ce document, car les résultats détaillés des tests et les preuves nécessaires à une cotation fiable ne figurent pas dans les éléments consultés. Les niveaux pourront être ajoutés à partir des résultats réels des tests.

## Conclusion

Ce projet m’a permis de suivre une démarche complète : développer une application, examiner ses échanges avec l’API, repérer des faiblesses dans le flux d’authentification, puis améliorer le stockage et la transmission du JWT ainsi que la gestion des sessions expirées. La prochaine étape est de valider ces changements par des tests côté client et côté serveur, puis de documenter leurs résultats.

## Note avant publication

Cette version ne contient pas de noms d’entreprise, de jetons, de mots de passe ni de données réelles. Avant de la publier, il faut aussi vérifier le contenu des autres fichiers et l’historique du dépôt afin de ne pas exposer des informations internes dans une ancienne version.
