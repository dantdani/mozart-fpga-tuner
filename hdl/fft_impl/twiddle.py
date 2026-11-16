import numpy as np

N = 4096
k = np.arange(N // 2)
angle = 2 * np.pi * k / N

re = np.cos(angle)
im = -np.sin(angle)

def to_q15(x):
    q = np.round(x * 32768).astype(np.int64)
    return np.clip(q, -32768, 32767).astype(np.int16)

re_q = to_q15(re)
im_q = to_q15(im)

with open("twiddle.mem", "w") as f:
    for r, i in zip(re_q, im_q):
        word = ((int(r) & 0xFFFF) << 16) | (int(i) & 0xFFFF)
        f.write(f"{word:08x}\n")
