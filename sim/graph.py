
import numpy as np, matplotlib.pyplot as plt
plt.rcParams.update({"font.size": 8, "axes.titlesize": 9})

signals  = ["impulse", "chirp", "E3 tone", "C4 tone", "A4 tone", "E5 tone"]
ours_max = [0.68, 1.28, 1.32, 2.19, 1.99, 2.01];  ours_rms = [0.68, 0.41, 0.26, 0.34, 0.28, 0.30]
xil_max  = [0.30, 2.21, 3.34, 3.92, 3.67, 3.37];  xil_rms  = [0.30, 0.90, 1.23, 1.22, 1.21, 1.20]

x, w = np.arange(len(signals)), 0.38
fig, axs = plt.subplots(1, 2, figsize=(7.2, 2.4), dpi=300)
for ax, ours, xil, floor, label, title in (
        (axs[0], ours_max, xil_max, 0.5 * np.sqrt(2), "ideal 16-bit rounding bound (0.71)", "Maximum error"),
        (axs[1], ours_rms, xil_rms, np.sqrt(2 / 12),  "ideal 16-bit rounding floor (0.41)", "RMS error")):
    ax.bar(x - w / 2, ours, w, label="This work, radix-2, round-to-nearest")
    ax.bar(x + w / 2, xil,  w, label="Xilinx xfft 9.1, radix-4 burst, truncation")
    ax.axhline(floor, color="k", ls="--", lw=0.8, label=label)
    ax.set(xticks=x, title=title, ylabel="error vs float64 FFT  [LSB of int16]")
    ax.set_xticklabels(signals, rotation=20, fontsize=8); ax.legend(fontsize=7); ax.grid(alpha=0.3)
fig.savefig("fig1_accuracy_vs_xilinx.png", bbox_inches="tight")
