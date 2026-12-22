"""
Práctica: resolución y metadatos de identificadores persistentes.
DOI dataset, DOI versión de software, DOI artículo, ORCID, Handle y ROR.

Requisitos: pip install requests pandas tabulate
Uso:        python pids_tabla.py
Salidas:    evidencias/*.json (fichas y respuestas), tabla_pids.csv, tabla_pids.html
"""
import json
import pathlib
import re

import pandas as pd
import requests

UA = {"User-Agent": "practica-PIDs/1.0 (mailto:jph652@alumnos.unican.es)"}
OUT = pathlib.Path("evidencias")
OUT.mkdir(exist_ok=True)


# ---------------------------------------------------------------- utilidades
def cadena_http(url):
    """Sigue redirecciones y devuelve la cadena (código + URL) y el destino final."""
    try:
        r = requests.get(url, headers=UA, allow_redirects=True, timeout=30)
        pasos = [{"status": h.status_code, "url": h.url,
                  "location": h.headers.get("Location")} for h in r.history]
        pasos.append({"status": r.status_code, "url": r.url, "location": None})
        return pasos, r.url, r
    except requests.RequestException as e:
        return [{"error": str(e)}], None, None


def api_json(url, accept="application/json"):
    r = requests.get(url, headers={**UA, "Accept": accept}, timeout=30)
    r.raise_for_status()
    return r.json()


def guardar(nombre, obj):
    (OUT / f"{nombre}.json").write_text(
        json.dumps(obj, ensure_ascii=False, indent=2), encoding="utf-8")


def texto_cadena(pasos):
    return " → ".join(str(p.get("status", "ERR")) for p in pasos)


def meta_html(html, nombres):
    """Extrae el primer <meta name=...> que coincida (citation_title, DC.title...)."""
    for n in nombres:
        m = re.search(rf'<meta[^>]+name="{re.escape(n)}"[^>]+content="([^"]+)"', html, re.I)
        if m:
            return m.group(1)
    return None


def valores_resolucion_doi(doi):
    """Valores del registro Handle subyacente al DOI y agencia de registro."""
    hs = api_json(f"https://doi.org/api/handles/{doi}")
    ra = api_json(f"https://doi.org/ra/{doi}")
    return hs, ra


# ------------------------------------------------------------- recursos DOI
def ficha_doi_datacite(nombre, doi, tipo_esperado):
    url = f"https://doi.org/{doi}"
    pasos, final, _ = cadena_http(url)
    hs, ra = valores_resolucion_doi(doi)
    dc = api_json(f"https://api.datacite.org/dois/{doi}")
    at = dc["data"]["attributes"]
    ficha = {
        "tipo_recurso": f"DOI {tipo_esperado.lower()}",
        "identificador": doi,
        "url_resolucion": url,
        "cadena_http": pasos,
        "destino_final": final,
        "agencia_registro": ra,
        "valores_handle_doi": hs,
        "api": f"DataCite REST: https://api.datacite.org/dois/{doi}",
        "tipo_comprobado": at["types"].get("resourceTypeGeneral"),
        "titulo": at["titles"][0]["title"],
        "version": at.get("version"),
        "relaciones": at.get("relatedIdentifiers"),
    }
    guardar(nombre, {"ficha": ficha, "respuesta_datacite": dc})
    return ficha


def ficha_doi_crossref(nombre, doi):
    url = f"https://doi.org/{doi}"
    pasos, final, _ = cadena_http(url)
    hs, ra = valores_resolucion_doi(doi)
    cr = api_json(f"https://api.crossref.org/works/{doi}")
    msg = cr["message"]
    ficha = {
        "tipo_recurso": "DOI artículo",
        "identificador": doi,
        "url_resolucion": url,
        "cadena_http": pasos,
        "destino_final": final,
        "agencia_registro": ra,
        "valores_handle_doi": hs,
        "api": f"Crossref REST: https://api.crossref.org/works/{doi}",
        "tipo_comprobado": msg.get("type"),
        "titulo": (msg.get("title") or [None])[0],
        "version": None,  # los artículos Crossref no suelen declarar versión
        "revista": (msg.get("container-title") or [None])[0],
    }
    guardar(nombre, {"ficha": ficha, "respuesta_crossref": cr})
    return ficha


# ------------------------------------------------------------------- ORCID
def ficha_orcid(orcid, doi_articulo_ref):
    url = f"https://orcid.org/{orcid}"
    pasos, final, _ = cadena_http(url)
    person = api_json(f"https://pub.orcid.org/v3.0/{orcid}/person")
    nom = person.get("name") or {}
    nombre = " ".join(filter(None, [
        (nom.get("given-names") or {}).get("value"),
        (nom.get("family-name") or {}).get("value")]))
    # Comprobación cruzada: ¿aparece este ORCID entre los autores del artículo PLOS?
    cr = api_json(f"https://api.crossref.org/works/{doi_articulo_ref}")
    autores = [a for a in cr["message"].get("author", [])
               if orcid in (a.get("ORCID") or "")]
    ficha = {
        "tipo_recurso": "ORCID (persona investigadora)",
        "identificador": orcid,
        "url_resolucion": url,
        "cadena_http": pasos,
        "destino_final": final,
        "api": f"ORCID Public API v3.0: https://pub.orcid.org/v3.0/{orcid}/person",
        "tipo_comprobado": "person",
        "titulo": nombre or "(nombre no público)",
        "version": None,
        "verificacion_articulo": {
            "doi": doi_articulo_ref,
            "orcid_en_metadatos_crossref": bool(autores),
            "autor_coincidente": autores,
        },
    }
    guardar("orcid", {"ficha": ficha, "respuesta_orcid_person": person})
    return ficha


# ------------------------------------------------------------------ Handle
def ficha_handle(hdl):
    url = f"https://hdl.handle.net/{hdl}"
    pasos, final, resp = cadena_http(url)
    # 1) Valores de resolución: lo que guarda el sistema Handle
    hs = api_json(f"https://hdl.handle.net/api/handles/{hdl}")
    valor_url = next((v["data"]["value"] for v in hs.get("values", [])
                      if v.get("type") == "URL"), None)
    # 2) Título: lo que describe el repositorio (Digital.CSIC) en la página final
    html = resp.text if resp is not None else ""
    titulo = meta_html(html, ["citation_title", "DC.title", "dc.title"])
    tipo = meta_html(html, ["DC.type", "dc.type", "citation_type"])
    ficha = {
        "tipo_recurso": "Handle",
        "identificador": hdl,
        "url_resolucion": url,
        "cadena_http": pasos,
        "destino_final": final,
        "valores_resolucion_handle": {"URL": valor_url,
                                      "tipos": [v.get("type") for v in hs.get("values", [])]},
        "api": f"Handle REST: https://hdl.handle.net/api/handles/{hdl} "
               f"+ metadatos HTML del repositorio",
        "tipo_comprobado": tipo,
        "titulo": titulo,
        "version": None,
    }
    guardar("handle", {"ficha": ficha, "respuesta_handle_api": hs,
                       "meta_repositorio": {"titulo": titulo, "tipo": tipo}})
    return ficha


# --------------------------------------------------------------------- ROR
def ficha_ror(ror_id):
    url = f"https://ror.org/{ror_id}"
    pasos, final, _ = cadena_http(url)
    org = api_json(f"https://api.ror.org/v2/organizations/{ror_id}")
    nombre = next((n["value"] for n in org.get("names", [])
                   if "ror_display" in n.get("types", [])), None)
    ficha = {
        "tipo_recurso": "ROR (organización)",
        "identificador": ror_id,
        "url_resolucion": url,
        "cadena_http": pasos,
        "destino_final": final,
        "api": f"ROR API v2: https://api.ror.org/v2/organizations/{ror_id}",
        "tipo_comprobado": ", ".join(org.get("types", [])),
        "titulo": nombre,
        "version": None,
        "estado": org.get("status"),
    }
    guardar("ror", {"ficha": ficha, "respuesta_ror": org})
    return ficha


# --------------------------------------------------------------- ejecución
def doi_de_zenodo(record_id):
    """Obtiene el DOI real del registro Zenodo (no se asume por el número)."""
    rec = api_json(f"https://zenodo.org/api/records/{record_id}")
    guardar(f"zenodo_{record_id}", rec)
    return rec["doi"]


if __name__ == "__main__":
    fichas = []
    tareas = [
        lambda: ficha_doi_datacite("doi_dataset", doi_de_zenodo(25061204), "Dataset"),
        # pandas v2.0.3: DOI de VERSIÓN (el DOI concepto es 10.5281/zenodo.3509134)
        lambda: ficha_doi_datacite("doi_software", "10.5281/zenodo.8092754", "Software"),
        lambda: ficha_doi_crossref("doi_articulo", "10.1038/s41597-025-06128-9"),
        lambda: ficha_orcid("0009-0004-5251-7674", "10.1371/journal.pone.0341045"),
        lambda: ficha_handle("10261/452595"),
        lambda: ficha_ror("059hsda18"),
    ]
    for t in tareas:
        try:
            fichas.append(t())
        except Exception as e:  # se registra el fallo sin parar el resto
            print("Fallo:", e)

    tabla = pd.DataFrame([{
        "Tipo de recurso": f["tipo_recurso"],
        "Tipo comprobado": f.get("tipo_comprobado"),
        "Identificador": f["identificador"],
        "URL de resolución": f["url_resolucion"],
        "Cadena HTTP": texto_cadena(f["cadena_http"]),
        "Destino final": f["destino_final"],
        "API consultada": f["api"],
        "Título / nombre": f["titulo"],
        "Versión": f["version"] or "—",
    } for f in fichas])

    tabla.to_csv("tabla_pids.csv", index=False)
    tabla.to_html("tabla_pids.html", index=False)
    try:
        print(tabla.to_markdown(index=False))
    except ImportError:
        print(tabla.to_string(index=False))
