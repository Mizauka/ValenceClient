# Third-Party Licenses & Notices

This application (`ValenceClient`) is licensed under the GNU General Public License v3.0 (`LICENSE`). The client ships with no built-in drug datasets by default; optional external pharmacological datasets from `ValenceDrugDataList` are licensed under CC BY-SA 4.0 (`LICENSE-DATA`).

It incorporates or depends on the following MIT-licensed open-source projects, whose copyright notices and permission notices are preserved below.

---

## Oyama's HRT Tracker

- **Source**: https://github.com/SmirnovaOyama/Oyama-s-HRT-Tracker
- **Usage**: Pharmacokinetic simulation models, calibration logic, and HRT parameter references incorporated via `ValencePKPD` and `ValenceDrugDataList`.

```text
MIT License

Copyright (c) 2025 Joseph Smirnova Oyama

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

## Valence Ecosystem Libraries

- **ValencePKPD** (https://github.com/Mizauka/ValencePKPD) — GNU General Public License v3.0 (includes Oyama's HRT Tracker MIT notice and Piru GPL-3.0 notice)
- **ValenceDrugDataList** (https://github.com/Mizauka/ValenceDrugDataList) — MIT License (package code; includes Oyama's HRT Tracker MIT notice) / CC BY-SA 4.0 (datasets)
- **ValanceUIFlutter** (https://github.com/Mizauka/ValanceUIFlutter) — MIT License

---

## Piru

- **Source**: https://github.com/kageroumado/piru
- **Upstream Commit**: `0cbcb99f586f9057da217fae100f2d5ba2a21460` (`2026-12-31`)
- **License**: GNU General Public License v3.0 (`LICENSE`)
- **Usage**: Multi-timescale log-shift tolerance & differential safety-endpoint equations, multi-phase formulation release & meal-lag kinetics, general RK4 Michaelis-Menten saturable elimination/prodrug activation, ICH M12 CYP/transporter mechanistic DDI & combined CNS depression load index, Borbély-inspired Two-Process Sleep Horizon, deterministic Gauss-Hermite quadrature IIV bands, and Empirical Bayes behavioral/wearable MAP personalization adapted into pure Dart in `ValencePKPD` under GPL-3.0 (2027-01-01).

