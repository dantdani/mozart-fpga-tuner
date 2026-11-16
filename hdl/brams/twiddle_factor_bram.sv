module twiddle_factor_bram(
	input wire [9:0] twiddle_addr,
	input wire read_en,
	output logic [15:0] twiddle_factor_real,
	output logic [15:0] twiddle_factor_imaginary,
	output logic twiddle_valid
	
	);

	//fft conststants stored and read from here for the tranforms
	//computation!
