"""Export one MNIST conv1 sample as packed INT8 tile vectors and INT32 golden outputs.

Requires the pretrained quantized weights and locally available MNIST test data.
Run from repository root: python3 scripts/gen_conv1.py
"""
import numpy as np
import torch
import torch.nn.functional as F
import torchvision

W = np.load("quant/lenet/features.0.weight.npy").astype(np.int64)
img = torchvision.datasets.MNIST("data", train=False, download=False)[0][0]
x = np.round(np.array(img, dtype=np.float64) / 255.0 * 127).astype(np.int64)
ref = F.conv2d(
    torch.tensor(x, dtype=torch.float64)[None, None],
    torch.tensor(W, dtype=torch.float64),
).numpy()[0]

def pack16(values):
    """Pack sixteen signed INT8 values; element 0 occupies the low byte."""
    assert len(values) == 16
    return format(sum((int(v) & 0xFF) << (8 * i)
                      for i, v in enumerate(values)), "032x")

n = 0
with (open("tb/conv1_a.mem", "w") as fa,
      open("tb/conv1_w.mem", "w") as fw,
      open("tb/conv1_exp.mem", "w") as fe):
    for f in range(6):
        wv = np.zeros(32, dtype=np.int64)
        wv[:25] = W[f, 0].flatten()
        for oy in range(24):
            for ox in range(24):
                av = np.zeros(32, dtype=np.int64)
                av[:25] = x[oy:oy+5, ox:ox+5].flatten()
                exp = int(av @ wv)
                assert exp == int(ref[f, oy, ox])

                for beat in range(2):
                    start = 16 * beat
                    fa.write(pack16(av[start:start+16]) + "\n")
                    fw.write(pack16(wv[start:start+16]) + "\n")
                fe.write(format(exp & 0xFFFFFFFF, "08x") + "\n")
                n += 1

print(f"Exported {n} conv1 outputs: integer dot products match PyTorch reference")
