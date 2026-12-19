#!/usr/bin/env python3
# =====================================================================
#  50_make_plots.py  (Personne 4)
#  Graphiques pour la soutenance a partir de results/latency_stats.json :
#    results/latency_comparison.png  (latence moyenne, echelle log, ecart-type)
#    results/latency_overhead.png    (surcout % relatif a Do53 sans protection)
#  Palette validee (guide dataviz) ; marques sobres ; valeurs etiquetees.
# =====================================================================
import json, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

P4 = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(P4, "results")
data = json.load(open(os.path.join(RES, "latency_stats.json")))
r = data["results"]
order = ["classic", "dnssec", "dot", "doh"]
COL = {"classic": "#257de0", "dnssec": "#00b894", "dot": "#f47230", "doh": "#f2a600"}
TXT, TXT2, GRID = "#191919", "#666666", "#dddddd"
labels = [r[k]["label"] for k in order]

def style(ax):
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    for s in ("left", "bottom"):
        ax.spines[s].set_color(GRID)
    ax.tick_params(colors=TXT2, labelsize=10)
    ax.set_axisbelow(True)

# ---------- 1) Latence moyenne (echelle log) -------------------------
means = [r[k]["mean_ms"] for k in order]
errs  = [r[k]["stdev_ms"] for k in order]
fig, ax = plt.subplots(figsize=(8, 4.6), dpi=150)
bars = ax.bar(labels, means, yerr=errs, capsize=4,
              color=[COL[k] for k in order], width=0.62,
              error_kw=dict(ecolor=TXT2, lw=1))
ax.set_yscale("log")
ax.yaxis.grid(True, color=GRID, lw=0.8)
ax.set_ylabel("Latence moyenne par requete (ms, echelle log)", color=TXT, fontsize=11)
ax.set_title("Cout de resolution DNS selon la protection",
             color=TXT, fontsize=13, fontweight="bold", pad=12)
for b, m in zip(bars, means):
    ax.annotate(f"{m:.2f} ms", (b.get_x()+b.get_width()/2, m),
                textcoords="offset points", xytext=(0, 5),
                ha="center", fontsize=10, color=TXT, fontweight="bold")
style(ax)
fig.text(0.5, 0.005,
         f"BIND 9.18 — loopback 127.0.0.1 — {data['n_per_config']} mesures/config, "
         f"cache chaud, nouvelle connexion par requete. Barres : ecart-type.",
         ha="center", fontsize=7.5, color=TXT2)
fig.tight_layout(rect=[0, 0.03, 1, 1])
fig.savefig(os.path.join(RES, "latency_comparison.png"))
plt.close(fig)

# ---------- 2) Surcout % vs Do53 sans protection ---------------------
ov_keys = ["dnssec", "dot", "doh"]
ov = [r[k]["overhead_vs_classic_pct"] for k in ov_keys]
fig, ax = plt.subplots(figsize=(8, 3.6), dpi=150)
ypos = range(len(ov_keys))
bars = ax.barh(list(ypos), ov, color=[COL[k] for k in ov_keys], height=0.6)
ax.set_xscale("log")
ax.set_yticks(list(ypos)); ax.set_yticklabels([r[k]["label"] for k in ov_keys])
ax.invert_yaxis()
ax.xaxis.grid(True, color=GRID, lw=0.8)
ax.set_xlabel("Surcout de latence vs Do53 sans protection (%, echelle log)",
              color=TXT, fontsize=11)
ax.set_title("Surcout relatif des contre-mesures",
             color=TXT, fontsize=13, fontweight="bold", pad=12)
for b, v in zip(bars, ov):
    ax.annotate(f"+{v:.0f} %", (v, b.get_y()+b.get_height()/2),
                textcoords="offset points", xytext=(6, 0),
                va="center", fontsize=10, color=TXT, fontweight="bold")
ax.set_xlim(right=max(ov)*2.2)
style(ax)
fig.tight_layout()
fig.savefig(os.path.join(RES, "latency_overhead.png"))
plt.close(fig)

print("[+] Graphiques ecrits :")
print("    results/latency_comparison.png")
print("    results/latency_overhead.png")
