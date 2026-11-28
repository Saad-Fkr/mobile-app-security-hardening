# Mobile App Security Hardening

A mobile application and API project used to document a development and security-hardening workflow. The accompanying report summarizes the review and remediation work.

## Project structure

- `frontend/Flutter/` — Flutter mobile application source.
- `backend/Application_CAMI/CAMI_APP/` — ASP.NET Framework API source.
- `rapport-revue-securite-mobile.md` — security review and remediation report.

## Configuration before running

Local and deployment configuration files are intentionally excluded. For the API, copy `Web.config.example` to `Web.config`, then set a connection string for your own development database and generate a strong JWT signing secret outside source control. Do not commit `Web.config` or production credentials.

For Flutter, install the Flutter SDK and dependencies listed in `pubspec.yaml`. Configure the API endpoint for the environment where you run the app.

This repository does not contain a database backup or production data.
