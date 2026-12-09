### Parse and render

| Program | Statements | UTF-8 bytes | Parse (ms) | Parse + render (ms) | Live memory Δ (MiB) |
|---|---:|---:|---:|---:|---:|
| small | 20 | 781 | 1.84 | 2.53 | 0.73 |
| medium | 200 | 8638 | 13.87 | 20.51 | 3.71 |
| large | 2000 | 92635 | 160.93 | 351.30 | 33.55 |

### Per-chunk parser cost

One 64-character update after a prefix, `OpenUIStreamParser.push()` against `OpenUIProgram.parse(prefix + chunk)` from scratch. "Whole program" averages 10 evenly spaced prefixes (the first two fall inside the 18 KB root statement of the large program); "after the root statement" averages 10 prefixes between the end of the root line and the end of the program.

| Program | Stream parser, whole program (ms) | Full re-parse, whole program (ms) | Stream parser, after root (ms) | Full re-parse, after root (ms) |
|---|---:|---:|---:|---:|
| small | 1.059 | 0.829 | 1.183 | 1.113 |
| medium | 9.408 | 7.666 | 9.520 | 8.212 |
| large | 111.192 | 90.894 | 118.082 | 100.848 |

### Streaming frame work

The 2,000-statement program through `OpenUIView.push()` at 40 evenly spaced 12-character updates (approximately 60 tokens/s at 20 provider flushes/s); intervening text is fast-forwarded in larger chunks. This is main-thread parser + evaluation + reconciliation work without artificial sleeping. Finalize is `end_stream()`: one full batch parse and reconcile.

| Updates | p50 (ms) | p95 (ms) | Max update (ms) | After root: updates | After root: p50 (ms) | After root: p95 (ms) | After root: max (ms) | Finalize (ms) |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 40 | 148.18 | 507.56 | 575.71 | 32 | 209.26 | 507.56 | 575.71 | 586.27 |

### Same measurements, nested program

A realistic shape: a short root of sections, each section a list of 20 rows that stream in right after it (2000 statements in the large case).

| Program | Stream parser, whole program (ms) | Full re-parse, whole program (ms) | Stream parser, after root (ms) | Full re-parse, after root (ms) |
|---|---:|---:|---:|---:|
| medium-nested | 8.533 | 7.104 | 8.830 | 8.707 |
| large-nested | 98.194 | 89.551 | 110.879 | 92.891 |

| Updates | p50 (ms) | p95 (ms) | Max update (ms) | After root: updates | After root: p50 (ms) | After root: p95 (ms) | After root: max (ms) | Finalize (ms) |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 40 | 121.75 | 256.70 | 280.31 | 40 | 121.75 | 256.70 | 280.31 | 262.19 |