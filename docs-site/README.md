# Documentation site

Markdown source lives in `documentation/`. Edit those files, not `docs-site/content`.

The copy script includes subfolders, turns README pages into indexes, and converts local links for GitHub Pages. Links to SQL and pipeline files point to the repository.

From this directory:

```powershell
./scripts/compile-local.ps1
```

Use Ruby 3.3 and Bundler. Nanoc's native dependencies also need a C compiler and make (for example `build-essential` on Debian/Ubuntu).

CI validates and compiles the site on relevant pull requests. The existing documentation deployment publishes it after merge to main.
