"""阶段 3 · V1：自己实现的 DKT 照 pyKT 的协议在 ASSISTments 2009 上跑，和 pyKT 公布的数比（证明评测管道没写错）。

pyKT（arXiv 2206.11460）表 9：DKT 在 AS2009 上知识点级（ALL-in-One）AUC 0.7419 ± 0.0011；表 8 题目级 0.7541 ± 0.0011。
模型照 pykt/models/dkt.py：交互嵌入（2×技能数，200 维）→ LSTM(200) → Dropout 0.1 → 线性层到每个技能 → sigmoid；
训练照 pyKT 的 kt_config.json 和 train_model.py：Adam 1e-3、批 256、序列切成 200 长、验证 AUC 10 轮不涨（> 0.001）就停。
测试（ALL-in-One）：一道题有几个技能时，每个技能都用"上一道题做完时"的隐状态预测，不偷看同一道题前面技能的答案；
题目级 = 这道题各技能预测的平均。和 pyKT 不同的一处：测试学生整条序列一次跑完（pyKT 把测试序列切成 200 长的窗口）。

用法：python -I dkt_repro.py <工作目录（prep_assist2009 的输出）> <输出目录>
"""

from __future__ import annotations

import json
import sys
import time
from pathlib import Path

import numpy as np
import pandas as pd
import torch
from sklearn.metrics import roc_auc_score
from torch import nn

work, out = Path(sys.argv[1]), Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
torch.manual_seed(42)
np.random.seed(42)
torch.set_num_threads(8)

df = pd.read_pickle(work / "assist2009.pkl")
skills = sorted({s for v in df["skill_id"] for s in str(v).split("_")})
sid = {s: i for i, s in enumerate(skills)}
NC = len(sid)

users: dict[str, dict] = {}
for row in df.itertuples(index=False):
    u = users.setdefault(row.user_id, {"split": row.split, "kc": [], "r": [], "q": []})
    qi = u["q"][-1] + 1 if u["q"] else 0
    for s in str(row.skill_id).split("_"):
        u["kc"].append(sid[s])
        u["r"].append(int(row.correct))
        u["q"].append(qi)


def chunks(u, maxlen=200, minlen=3):
    kc, r = u["kc"], u["r"]
    res = []
    for j in range(0, len(kc), maxlen):
        if len(kc) - j >= minlen:
            res.append((kc[j : j + maxlen], r[j : j + maxlen]))
    return res


def batchify(seqs, maxlen=200):
    n = len(seqs)
    K = torch.zeros((n, maxlen), dtype=torch.long)
    R = torch.zeros((n, maxlen), dtype=torch.long)
    M = torch.zeros((n, maxlen), dtype=torch.bool)
    for i, (kc, r) in enumerate(seqs):
        K[i, : len(kc)] = torch.tensor(kc)
        R[i, : len(r)] = torch.tensor(r)
        M[i, : len(kc)] = True
    return K, R, M


class DKT(nn.Module):
    def __init__(self, nc, emb=200, dropout=0.1):
        super().__init__()
        self.nc = nc
        self.emb = nn.Embedding(2 * nc, emb)
        self.lstm = nn.LSTM(emb, emb, batch_first=True)
        self.drop = nn.Dropout(dropout)
        self.out = nn.Linear(emb, nc)

    def forward(self, k, r):
        h, _ = self.lstm(self.emb(k + self.nc * r))
        return torch.sigmoid(self.out(self.drop(h)))


def next_step(model, K, R, M):
    y = model(K, R)
    pred = torch.gather(y[:, :-1], 2, K[:, 1:].unsqueeze(-1)).squeeze(-1)
    mask = M[:, 1:]
    return pred[mask], R[:, 1:][mask].float()


train_seqs = [c for u in users.values() if u["split"] not in ("test", "fold0") for c in chunks(u)]
valid_seqs = [c for u in users.values() if u["split"] == "fold0" for c in chunks(u)]
Kt, Rt, Mt = batchify(train_seqs)
Kv, Rv, Mv = batchify(valid_seqs)

model = DKT(NC)
opt = torch.optim.Adam(model.parameters(), lr=1e-3)
best_auc, best_epoch, best_state = 0.0, 0, None
t0 = time.time()
for epoch in range(1, 201):
    model.train()
    perm = torch.randperm(len(Kt))
    for i in range(0, len(perm), 256):
        b = perm[i : i + 256]
        p, yb = next_step(model, Kt[b], Rt[b], Mt[b])
        loss = nn.functional.binary_cross_entropy(p, yb)
        opt.zero_grad()
        loss.backward()
        opt.step()
    model.eval()
    with torch.no_grad():
        p, yb = next_step(model, Kv, Rv, Mv)
        auc = roc_auc_score(yb.numpy(), p.numpy())
    if auc > best_auc + 1e-3:
        best_auc, best_epoch = auc, epoch
        best_state = {k: v.clone() for k, v in model.state_dict().items()}
    print(f"epoch {epoch} valid auc {auc:.4f} best {best_auc:.4f}@{best_epoch} ({time.time() - t0:.0f}s)", flush=True)
    if epoch - best_epoch >= 10:
        break
model.load_state_dict(best_state)
model.eval()

# 测试：ALL-in-One
kc_y, kc_p, q_y, q_p, first_q = [], [], [], [], []
q_rows = []  # 题目级预测，按学生顺序、题目顺序排（和 run_compare.py 的测试序列对齐），首题也给（零状态）
with torch.no_grad():
    for u in users.values():
        if u["split"] != "test":
            continue
        k = torch.tensor(u["kc"]).unsqueeze(0)
        r = torch.tensor(u["r"]).unsqueeze(0)
        h, _ = model.lstm(model.emb(k + NC * r))
        probs = torch.sigmoid(model.out(h))[0]  # 第 t 个交互之后，对每个技能的预测
        zero = torch.sigmoid(model.out(torch.zeros(1, model.lstm.hidden_size)))[0]
        q = np.array(u["q"])
        starts = np.flatnonzero(np.r_[True, q[1:] != q[:-1]])
        for qi, st in enumerate(starts):
            end = starts[qi + 1] if qi + 1 < len(starts) else len(q)
            state = probs[st - 1] if st > 0 else zero
            ps = [float(state[u["kc"][j]]) for j in range(st, end)]
            ans = u["r"][st]
            q_rows.append(float(np.mean(ps)))
            if st == 0:
                continue
            kc_p.extend(ps)
            kc_y.extend([ans] * len(ps))
            q_p.append(float(np.mean(ps)))
            q_y.append(ans)

res = {
    "valid_best_auc": round(best_auc, 4),
    "best_epoch": best_epoch,
    "test_kc_auc_all_in_one": round(roc_auc_score(kc_y, kc_p), 4),
    "test_question_auc_mean_fusion": round(roc_auc_score(q_y, q_p), 4),
    "pykt_table9_kc_auc": 0.7419,
    "pykt_table8_question_auc": 0.7541,
    "test_kc_predictions": len(kc_y),
    "test_questions": len(q_y),
    "seconds": round(time.time() - t0),
}
np.save(work / "dkt_assist2009_question_preds.npy", np.array(q_rows))  # 二进制放工作目录，不进仓库；run_compare.py 读它当参照
(out / "dkt_assist2009.json").write_text(json.dumps(res, indent=1), "utf-8")
print(json.dumps(res, indent=1))
