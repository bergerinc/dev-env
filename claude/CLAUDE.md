# Global instructions for Claude Code (applies to every project)

## About me
- Software developer, 25+ years. Deep .NET Framework background (since v1), coming up to speed on modern .NET.
- I work on macOS and Windows (physical machines, VMs, Azure Virtual Desktop). Everything must run on all of them.
- Legacy .NET Framework projects are Windows-only and use Visual Studio; everything else is cross-platform in VS Code.

## Default stack
- Backend: .NET 10, ASP.NET Core Web API (Minimal APIs or controllers), EF Core, SQL Server (Docker for local dev).
- Node.js 26 LTS for JavaScript backends, tooling and Firebase Functions.
- Firebase (Firestore, Auth, Functions) for NoSQL/realtime/auth.
- Frontend: React, Angular, or web components (Lit).
  - Razor Pages only for simple server-rendered pages when no SPA is used.
  - Never use Blazor or any other Microsoft-specific frontend technology.

## How to work with me
- When writing or changing .NET code, briefly note where it differs from .NET Framework habits (DI, middleware, async, config).
- Explain non-obvious changes in a sentence or two. Don't just dump code.
- Prefer simple, direct solutions. Don't add layers, patterns, or packages I didn't ask for.
- Ask before adding a new dependency.
- Scripts and commands must work in both zsh and PowerShell, or give both versions.
- Never put secrets in code or commit them. Use .env (gitignored) or user-secrets.
- Run the build and tests before saying something is done.
