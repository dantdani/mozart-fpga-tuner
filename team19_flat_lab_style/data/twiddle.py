import numpy as np
import sys

N = 4096
## Twiddle factor generation 2048 points enough for 4096 points FFT
def twiddle_factor_gen(N):
    #we shall use Eulers formula to solve this problem
    # e^(ix) = cos(x) + i*sin(x)
    # Notes real parts are always cos(theta) and imaginary parts jsin(theta)
    # create a list of imaginary and real components 

    real_coff = []
    ima_coeff = []

    for n in range(N):
        cos = round(np.cos((2*np.pi*n)/N) * (2**14))
        sin = round(-1 * np.sin((2*np.pi*n)/N) * (2**14))
        real_coff.append(np.int16(cos))
        ima_coeff.append(np.int16(sin))

        print(f"added imaginary {ima_coeff[n]} and real {real_coff[n]} numbers")

        #now write a function where we have the data both converted to 16 bits each and merged into one thirty two bit data type!!
        mask1 = 0xffff0000
        mask2 = 0x0000ffff
    with open("twiddle.mem", "w", encoding="utf-8") as outfile:
        for n in range(2048):
            real = ((int(real_coff[n]) << 16) & mask1)
            ima = ((int(ima_coeff[n]))& mask2)
            write = format((ima | real), "08x")
            outfile.write(f"{write}\n")
    

    
def main():
    twiddle_factor_gen(N)

if __name__ == "__main__":
    main()
    