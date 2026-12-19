#!/usr/bin/env python3
# =====================================================================
#  40_latency_bench.py  (Personne 4)
#  Mesure reproductible du cout de resolution selon la protection :
#     classic  : Do53 recursif SANS validation        (reference)
#     dnssec   : Do53 recursif AVEC validation DNSSEC
#     dot      : DNS over TLS   (port 853)
#     doh      : DNS over HTTPS (port 443, /dns-query)
#
#  Chronometrage EN PROCESSUS avec time.perf_counter (dnspython) :
#  chaque iteration ouvre une nouvelle connexion -> le cout inclut, pour
#  DoT/DoH, la negociation TLS (cas realiste par requete).
#
#  Produit : results/latency_raw.csv + results/latency_stats.json
#  Prerequis : ilot local demarre (scripts/_setup_local_island.sh).
#  Usage : python3 scripts/40_latency_bench.py [--n 60] [--warmup 10]
# =====================================================================
import argparse, csv, json, os, ssl, statistics, time
import dns.message, dns.query, dns.rdatatype

P4 = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CA = os.path.join(P4, "configs", "tls", "resolver.crt")
HOST = "resolver.lab.test"
QNAME = "bank.lab.test"

def tls_ctx():
    ctx = ssl.create_default_context(cafile=CA)
    ctx.check_hostname = True
    return ctx

def make_query(dnssec=False):
    q = dns.message.make_query(QNAME, dns.rdatatype.A, want_dnssec=dnssec)
    return q

def one_shot(kind, ports):
    """Renvoie la latence en millisecondes d'une resolution."""
    if kind == "classic":
        q = make_query(False)
        t = time.perf_counter()
        dns.query.udp(q, "127.0.0.1", port=ports["classic"], timeout=5)
        return (time.perf_counter() - t) * 1000.0
    if kind == "dnssec":
        q = make_query(True)
        t = time.perf_counter()
        dns.query.udp(q, "127.0.0.1", port=ports["dnssec"], timeout=5)
        return (time.perf_counter() - t) * 1000.0
    if kind == "dot":
        q = make_query(False)
        t = time.perf_counter()
        dns.query.tls(q, "127.0.0.1", port=ports["dot"], timeout=5,
                      ssl_context=tls_ctx(), server_hostname=HOST)
        return (time.perf_counter() - t) * 1000.0
    if kind == "doh":
        q = make_query(False)
        url = f"https://127.0.0.1:{ports['doh']}/dns-query"
        t = time.perf_counter()
        dns.query.https(q, url, timeout=5, verify=CA)
        return (time.perf_counter() - t) * 1000.0
    raise ValueError(kind)

def pctl(sorted_vals, p):
    if not sorted_vals:
        return None
    k = max(0, min(len(sorted_vals) - 1, int(round((p/100.0)*len(sorted_vals) + 0.5)) - 1))
    return sorted_vals[k]

def stats_of(vals):
    s = sorted(vals)
    n = len(s)
    return {
        "n": n,
        "mean_ms": round(statistics.fmean(s), 3),
        "median_ms": round(statistics.median(s), 3),
        "min_ms": round(s[0], 3),
        "max_ms": round(s[-1], 3),
        "stdev_ms": round(statistics.stdev(s), 3) if n > 1 else 0.0,
        "p95_ms": round(pctl(s, 95), 3),
    }

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--n", type=int, default=60, help="mesures par configuration")
    ap.add_argument("--warmup", type=int, default=10, help="requetes d'echauffement (ignorees)")
    ap.add_argument("--classic", type=int, default=int(os.environ.get("PLAIN_PORT", 5301)))
    ap.add_argument("--dnssec",  type=int, default=int(os.environ.get("VAL_PORT", 5300)))
    ap.add_argument("--dot",     type=int, default=int(os.environ.get("VAL_DOT", 5853)))
    ap.add_argument("--doh",     type=int, default=int(os.environ.get("VAL_DOH", 5443)))
    args = ap.parse_args()
    ports = {"classic": args.classic, "dnssec": args.dnssec, "dot": args.dot, "doh": args.doh}
    configs = ["classic", "dnssec", "dot", "doh"]
    labels = {"classic": "Do53 (sans protection)", "dnssec": "Do53 + DNSSEC",
              "dot": "DNS over TLS (DoT)", "doh": "DNS over HTTPS (DoH)"}

    os.makedirs(os.path.join(P4, "results"), exist_ok=True)
    raw_path = os.path.join(P4, "results", "latency_raw.csv")
    json_path = os.path.join(P4, "results", "latency_stats.json")

    raw_rows, per_cfg = [], {}
    print(f"[*] Echauffement : {args.warmup} | Mesures : {args.n} par configuration\n")
    for cfg in configs:
        # Echauffement (remplit le cache du resolveur, etablit le chemin)
        for _ in range(args.warmup):
            try: one_shot(cfg, ports)
            except Exception: pass
        vals = []
        for i in range(args.n):
            try:
                ms = one_shot(cfg, ports)
                vals.append(ms); raw_rows.append((cfg, i + 1, round(ms, 4)))
            except Exception as e:
                raw_rows.append((cfg, i + 1, f"ERREUR:{type(e).__name__}"))
        per_cfg[cfg] = stats_of(vals) if vals else {"n": 0}
        st = per_cfg[cfg]
        print(f"  {labels[cfg]:28s} n={st.get('n',0):3d}  "
              f"moy={st.get('mean_ms','?')}ms  med={st.get('median_ms','?')}ms  "
              f"p95={st.get('p95_ms','?')}ms  ec-type={st.get('stdev_ms','?')}ms")

    base = per_cfg["classic"].get("mean_ms")
    for cfg in configs:
        m = per_cfg[cfg].get("mean_ms")
        per_cfg[cfg]["overhead_vs_classic_pct"] = (
            round((m - base) / base * 100.0, 1) if (base and m is not None) else None)
        per_cfg[cfg]["label"] = labels[cfg]

    with open(raw_path, "w", newline="") as f:
        w = csv.writer(f); w.writerow(["config", "iteration", "latency_ms"]); w.writerows(raw_rows)

    out = {
        "generated_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "method": "dnspython in-process perf_counter; nouvelle connexion par requete; "
                  "cache chaud (echauffement) ; loopback 127.0.0.1 ; BIND 9.18",
        "query": f"{QNAME} A",
        "warmup": args.warmup, "n_per_config": args.n,
        "baseline": "classic",
        "results": per_cfg,
    }
    with open(json_path, "w") as f:
        json.dump(out, f, indent=2, ensure_ascii=False)

    print(f"\n[+] CSV brut   : {raw_path}")
    print(f"[+] Stats JSON : {json_path}")
    print("\n[*] Surcout moyen relatif a Do53 sans protection :")
    for cfg in configs:
        o = per_cfg[cfg]["overhead_vs_classic_pct"]
        print(f"    {labels[cfg]:28s} {'+' if (o or 0)>=0 else ''}{o}%")

if __name__ == "__main__":
    main()
