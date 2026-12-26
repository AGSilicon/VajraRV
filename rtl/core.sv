// In-order RV32 pipeline. Both memory ports assume combinational reads.
module core(
    input logic clk, reset, timer_irq,
    output logic [31:0] pc, addr, wdata,
    input logic [31:0] insn, rdata,
    output logic [3:0] we,
    output logic fault, retire, irq_taken
);
    logic [31:0] rf[0:31];
    logic [31:0] dpc, di, xp, i, ma, ms, wd;
    logic dv, xv, mv, wv, ml;
    logic [4:0] mr, wr;
    logic [2:0] mf;
    logic [3:0] mask;
    logic [31:0] status, mie, vector, epc, cause, scratch;
    wire pending_irq = status[3] && mie[7] && timer_irq;
    assign irq_taken = pending_irq && !dv && !xv;
    assign retire = wv;
    assign addr = ma;
    assign wdata = ms;
    assign we = mv ? mask : 0;

    // MEM bypass includes sign extension and byte lane selection.
    wire [31:0] lane = rdata >> {ma[1:0],3'b0};
    logic [31:0] result;
    always_comb begin
        result = ma;
        if (ml) case (mf)
            0: result = {{24{lane[7]}},lane[7:0]};
            1: result = {{16{lane[15]}},lane[15:0]};
            4: result = {24'b0,lane[7:0]};
            5: result = {16'b0,lane[15:0]};
            default: result = lane;
        endcase
    end
    function automatic logic [31:0] operand(input logic [4:0] r);
        if (r == 0) return 0;
        if (mv && mr == r) return result;
        if (wv && wr == r) return wd;
        return rf[r];
    endfunction
    wire [31:0] a = operand(i[19:15]);
    wire [31:0] b = operand(i[24:20]);
    wire [6:0] op = i[6:0];
    wire [2:0] f = i[14:12];
    wire [31:0] imm = {{20{i[31]}},i[31:20]};
    wire [31:0] rhs = op == 7'h13 ? imm : b;
    wire [31:0] upper = {i[31:12],12'b0};
    wire signed [63:0] product = $signed({a[31],a}) * $signed({f==1 && b[31],b});
    wire [63:0] unsigned_product = a*b;
    wire div_overflow = a==32'h80000000 && b==32'hffffffff;
    wire [11:0] csr = i[31:20];
    logic [31:0] old, value, target, newcsr;
    logic jump, write_rd, bad, ecall, mret, write_csr;
    logic [3:0] stores;
    wire [31:0] src = f[2] ? {27'b0,i[19:15]} : a;
    always_comb begin
        case (csr)
            'h300: old = status;
            'h304: old = mie;
            'h305: old = vector;
            'h340: old = scratch;
            'h341: old = epc;
            'h342: old = cause;
            'h344: old = timer_irq ? 128 : 0;
            default: old = 0; // includes mhartid
        endcase
        case (f[1:0])
            2: newcsr = old | src;
            3: newcsr = old & ~src;
            default: newcsr = src;
        endcase
    end

    always_comb begin
        value = xp + 4;
        target = 0;
        jump = 0;
        write_rd = 1;
        bad = 0;
        stores = 0;
        ecall = 0;
        mret = 0;
        write_csr = 0;
        case (op)
            'h37: value = upper;
            'h17: value = xp + upper;
            'h6f: begin
                jump = 1;
                target = xp + {{12{i[31]}},i[19:12],i[20],i[30:21],1'b0};
            end
            'h67: begin
                jump = 1;
                target = (a + imm) & ~32'd1;
                bad = f != 0;
            end
            'h63: begin
                write_rd = 0;
                target = xp + {{20{i[31]}},i[7],i[30:25],i[11:8],1'b0};
                case (f)
                    0: jump = a == b;
                    1: jump = a != b;
                    4: jump = $signed(a) < $signed(b);
                    5: jump = $signed(a) >= $signed(b);
                    6: jump = a < b;
                    7: jump = a >= b;
                    default: bad = 1;
                endcase
            end
            'h03, 'h23: begin
                value = a + (op[5] ? {imm[31:5],i[11:7]} : imm);
                write_rd = !op[5];
                bad = (op[5] ? f > 2 : (f==3 || f>5)) ||
                      (f[1:0]==1 && value[0]) || (f==2 && |value[1:0]);
                if (op[5]) stores = (f==0 ? 4'h1 : f==1 ? 4'h3 : 4'hf) << value[1:0];
            end
            'h13, 'h33: begin
                if (op[5] && i[31:25]==1) case (f)
                    0: value = unsigned_product[31:0];
                    1,2: value = product[63:32];
                    3: value = unsigned_product[63:32];
                    4: value = b==0 ? '1 : div_overflow ? a : $unsigned($signed(a)/$signed(b));
                    5: value = b==0 ? '1 : a/b;
                    6: value = b==0 ? a : div_overflow ? 0 : $unsigned($signed(a)%$signed(b));
                    7: value = b==0 ? a : a%b;
                endcase
                else begin
                    if (op[5] || f==1 || f==5)
                        bad = i[31:25]!=0 && !(i[31:25]==32 && (f==5 || (op[5] && f==0)));
                    case (f)
                        0: value = op[5] && i[30] ? a-rhs : a+rhs;
                        1: value = a << rhs[4:0];
                        2: value = {31'b0,$signed(a)<$signed(rhs)};
                        3: value = {31'b0,a<rhs};
                        4: value = a ^ rhs;
                        5: value = i[30] ? $unsigned($signed(a) >>> rhs[4:0]) : a >> rhs[4:0];
                        6: value = a | rhs;
                        7: value = a & rhs;
                    endcase
                end
            end
            'h0f: write_rd = 0;
            'h73: begin
                value = old;
                write_rd = f!=0;
                write_csr = f!=0 && (f[1:0]==1 || i[19:15]!=0);
                ecall = i=='h73;
                mret = i=='h30200073;
                jump = ecall || mret;
                target = ecall ? vector : epc;
                bad = f==4 || (f==0 && !jump && i!='h10500073);
            end
            default: bad = 1;
        endcase
        fault = xv && (bad || (jump && |target[1:0]));
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            pc <= 0;
            dv <= 0;
            xv <= 0;
            mv <= 0;
            wv <= 0;
            status <= 0;
            mie <= 0;
            vector <= 0;
            epc <= 0;
            cause <= 0;
            scratch <= 0;
        end else begin
            if (wv && wr!=0) rf[wr] <= wd;
            wv <= mv;
            wr <= mr;
            wd <= result;
            mv <= xv && !fault && !ecall;
            mr <= write_rd ? i[11:7] : 0;
            ma <= value;
            ms <= b << {value[1:0],3'b0};
            mask <= stores;
            ml <= op=='h03;
            mf <= f;

            // Drain younger stages before interrupting at the next fetch PC.
            dpc <= pc;
            di <= insn;
            dv <= !pending_irq;
            if (!pending_irq) pc <= pc+4;
            xp <= dpc;
            i <= di;
            xv <= dv;
            if (xv && jump) begin
                dv <= 0;
                xv <= 0;
                pc <= target;
            end
            if (irq_taken || (xv && ecall)) begin
                pc <= vector;
                epc <= irq_taken ? pc : xp;
                cause <= irq_taken ? 32'h80000007 : 11;
                status[7] <= status[3];
                status[3] <= 0;
                status[12:11] <= 3;
            end else if (xv && mret) begin
                status[3] <= status[7];
                status[7] <= 1;
            end else if (xv && write_csr) case (csr)
                'h300: status <= newcsr;
                'h304: mie <= newcsr;
                'h305: vector <= newcsr & ~32'd3;
                'h340: scratch <= newcsr;
                'h341: epc <= newcsr & ~32'd3;
                'h342: cause <= newcsr;
                default: ;
            endcase
        end
    end
endmodule
