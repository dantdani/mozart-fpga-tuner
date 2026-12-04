import numpy as np
import sys

N = 4096

## Hann coefficient generation for 4096 point FFT
def hann_coefficient_gen(N):
    # Hann window formula:
    # w[n] = 0.5 * (1 - cos(2*pi*n/(N-1)))
    # we need 4096 coefficients for our 4096 point FFT

    hann_coeff = []

    for n in range(N):
        coeff = 0.5 * (1 - np.cos((2 * np.pi * n) / (N - 1)))

        # convert to unsigned 16 bit fixed point Q0.16
        fixed_coeff = round(coeff * (2**16))

        # clamp since max unsigned 16 bit value is 65535
        fixed_coeff = min(65535, max(0, fixed_coeff))

        hann_coeff.append(np.uint16(fixed_coeff))

        print(f"added hann coefficient {hann_coeff[n]}")

    # write coefficients as 16 bit hexadecimal values
    mask = 0x0000ffff

    with open("hann_coeffs.mem", "w", encoding="utf-8") as outfile:
        for n in range(N):
            coeff = int(hann_coeff[n]) & mask
            write = format(coeff, "04x")
            outfile.write(f"{write}\n")


def main():
    hann_coefficient_gen(N)


if __name__ == "__main__":
    main()
