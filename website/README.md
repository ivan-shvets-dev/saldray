# Saldray website

The website lives at [saldray.demiocraft.pt](https://saldray.demiocraft.pt), in European Portuguese and English. It is static HTML with one stylesheet and no JavaScript.

- `src/site.json`: the app's name, the store names, the domain and the contact details (here a placeholder email).
- `src/pages/`: one file per page, at its output path.
- `src/partials/`, `src/templates/`: the shared pieces and the legal-page shell.
- `tools/build_site.py`: builds every page, `sitemap.xml` and `robots.txt` into `public/`. It uses only the Python 3 standard library.
- `tools/check_site.py`: checks the built pages.
- `tools/serve.py`: a local preview with the same clean URLs and headers as the host.

```sh
python3 tools/build_site.py
python3 tools/serve.py     # http://127.0.0.1:8765
```

The films and the privacy-policy source are not in this repository. The pages show the films' posters instead.
