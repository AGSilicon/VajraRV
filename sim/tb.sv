module tb;
    bit clk, reset=1;
    always #5 clk = !clk;
    logic [31:0] ram [0:32767];
    logic [31:0] pc, addr, wdata, rdata, insn, gpio;
    logic [3:0] we;
    logic [63:0] ticks, compare;
    logic fault, retire, irq_taken;
    int retired, interrupts;
    string image;
    wire timer_irq = ticks >= compare;
    core cpu(.*);
    initial begin
        if (!$value$plusargs("image=%s",image)) $fatal(1,"Missing image");
        $readmemh(image,ram);
        if ($test$plusargs("trace")) begin
            $dumpfile("build/core.vcd");
            $dumpvars(0,cpu);
        end
        #20 reset=0;
    end
    assign insn = ram[pc[16:2]];
    always_comb case(addr)
        'h2000000: rdata = ticks[31:0];
        'h2000004: rdata = ticks[63:32];
        'h2000008: rdata = compare[31:0];
        'h200000c: rdata = compare[63:32];
        'h10000008: rdata = gpio;
        default: rdata = addr < 131072 ? ram[addr[16:2]] : 0;
    endcase
    always @(posedge clk) begin
        if (reset) begin
            ticks <= 0;
            compare <= '1;
            gpio <= 0;
            retired <= 0;
            interrupts <= 0;
        end else begin
            ticks <= ticks+1;
            if (retire) retired <= retired+1;
            if (irq_taken) interrupts <= interrupts+1;
            if (fault || pc>=131072 || ticks>=2000000)
                $fatal(1,"Fault or timeout pc=%h execute=%h instruction=%h",pc,cpu.xp,cpu.i);
            if (|we) begin
                if (addr < 131072) begin
                    for (int j=0;j<4;j++)
                        if (we[j]) ram[addr[16:2]][8*j+:8] <= wdata[8*j+:8];
                end else case(addr)
                    'h2000008: compare[31:0] <= wdata;
                    'h200000c: compare[63:32] <= wdata;
                    'h10000000: $write("%c",wdata[7:0]);
                    'h10000008: gpio <= wdata;
                    'h10000004: begin
                        if (wdata!=1 || ($test$plusargs("rtos") && interrupts<3))
                            $fatal(1,"Firmware failed: %d",wdata);
                        $display("PASS cycles=%0d retired=%0d timer_irqs=%0d",ticks,retired,interrupts);
                        $finish;
                    end
                    default: $fatal(1,"Bad store %h",addr);
                endcase
            end
        end
    end
endmodule
