module cocotb_iverilog_dump();
initial begin
    string dumpfile_path;    if ($value$plusargs("dumpfile_path=%s", dumpfile_path)) begin
        $dumpfile(dumpfile_path);
    end else begin
        $dumpfile("/home/dandi/6205/fa26-6205-team19/sim/sim_build/fft_impl.fst");
    end
    $dumpvars(0, fft_impl);
end
endmodule
