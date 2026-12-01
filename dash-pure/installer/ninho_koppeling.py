import os
import subprocess

NINHO_REPO = "https://github.com/JLTelectronics/ninho.git"
NINHO_COMMIT = "135c0be2ba2c6f0d671431c62cb1e0cc6cbbb2fe"

HIER = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HIER)

def _tool(map_):
    t = os.path.join(map_, "tool", "ninho")
    return t if os.path.isfile(t) else None

def _commit(map_):
    r = subprocess.run(["git", "-C", map_, "rev-parse", "HEAD"], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""

def vind(ophalen=False):
    eigen = os.environ.get("NINHO_DIR")
    if eigen:
        t = _tool(os.path.expanduser(eigen))
        return (t, "NINHO_DIR: %s" % eigen) if t else (None, "geen tool/ninho in NINHO_DIR=%s" % eigen)
    naast = os.path.join(os.path.dirname(os.path.dirname(os.path.realpath(PROJ))), "ninho")
    if _tool(naast):
        c = _commit(naast)
        if c == NINHO_COMMIT:
            return _tool(naast), "naast de repo: %s (%s)" % (naast, c[:7])
        if c:
            return None, ("%s staat op %s, verwacht %s (git -C %s checkout %s, of zet NINHO_DIR)"
                          % (naast, c[:7], NINHO_COMMIT[:7], naast, NINHO_COMMIT[:7]))
    cache = os.path.join(os.path.expanduser("~/.cache/pardal"), "ninho-" + NINHO_COMMIT[:12])
    if _tool(cache) and _commit(cache) == NINHO_COMMIT:
        return _tool(cache), "cache: %s" % cache
    if not ophalen:
        return None, "Ninho nog niet opgehaald (gebeurt bij de installatie: %s @ %s)" % (NINHO_REPO, NINHO_COMMIT[:7])
    os.makedirs(os.path.dirname(cache), exist_ok=True)
    if not os.path.isdir(cache):
        r = subprocess.run(["git", "clone", "-q", NINHO_REPO, cache])
        if r.returncode != 0:
            return None, "Ninho ophalen mislukt (%s)" % NINHO_REPO
    subprocess.run(["git", "-C", cache, "fetch", "-q", "origin"], capture_output=True)
    r = subprocess.run(["git", "-C", cache, "checkout", "-q", "--detach", NINHO_COMMIT], capture_output=True, text=True)
    if r.returncode != 0 or _commit(cache) != NINHO_COMMIT:
        return None, "Ninho-commit %s niet gevonden in %s" % (NINHO_COMMIT[:7], NINHO_REPO)
    return _tool(cache), "opgehaald: %s (%s)" % (cache, NINHO_COMMIT[:7])

if __name__ == "__main__":
    t, uitleg = vind(ophalen=True)
    print(t or "")
    raise SystemExit(0 if t else uitleg)
