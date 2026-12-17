# Project: <name>

<!-- One or two sentences on what this app does and who it's for. -->

## Stack
- API: .NET 10 Web API in /api
- Web: <React | Angular | Lit> in /web
- Data: SQL Server (compose.sqlserver.yaml) / Firebase

## Commands
- Start database: `docker compose -f compose.sqlserver.yaml up -d`
- Run API: `dotnet run --project api`
- Run web: `cd web && npm run dev`
- Tests: `dotnet test` / `cd web && npm test`

## Rules for this project
<!-- Anything specific: naming, folder layout, things to never touch. -->
