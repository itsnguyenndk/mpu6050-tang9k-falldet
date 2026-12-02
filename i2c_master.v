//run at 100khz

module i2c_master(
    input clk,
    input btn_s1,
    input btn_s2,
    input start_i2c, //start sig from mpu io
    input no_stop, // continue receive read or write data
    input [7:0] data_in,
    input rw, // r = 1, w = 0

    inout wire sda,
    inout wire scl,

    output reg [7:0] data_out,
    output reg done_status
);
    reg scl_out, sda_out;
    assign sda = sda_out ? 1'bz : 1'b0;
    assign scl = scl_out ? 1'bz : 1'b0;

    wire rst_n;
    assign rst_n = btn_s1;

    //clock divider
    //the tang runs at 27mhz
    //the mpu 6050 is at 100khz
    localparam COUNT_THRESHOLD = 270 - 9'b1; //27mhz / 100khz count from 0 so minus 1
    reg [8:0] clk_cnt;
    wire tick = (clk_cnt == COUNT_THRESHOLD); // 

    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) clk_cnt <= 9'b0;
        else if (tick) clk_cnt <= 9'b0;
        else clk_cnt <= clk_cnt + 9'b1;
    end


    //state declaration
    localparam [2:0]
    IDLE    = 3'd0,
    START   = 3'd1,
    WRITE   = 3'd2,
    ACK     = 3'd3,
    READ    = 3'd4,
    NACK    = 3'd5,
    STOP    = 3'd6,
    HOLD = 3'd7;

    reg [2:0] state;
    reg [1:0] phase;
    reg got_ack;
    reg [2:0] bit_cnt;

    //MPU-6050 RW addr
    

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state   <= IDLE;
            phase   <= 2'd0;
            bit_cnt <= 3'd7;
            got_ack <= 1'b0;
            scl_out <= 1'b1;
            sda_out <= 1'b1;
            done_status <= 1'b0;
        end else begin
            done_status <= 1'b0;
            if (state == IDLE) begin
                scl_out <= 1'b1;
                sda_out <= 1'b1;
                phase <= 2'd0;
                bit_cnt <= 3'd7;
                done_status <= 1'b0;
                if (start_i2c && !done_status) begin
                    got_ack <= 1'b0;
                    state <= START;
                end
            end else if (tick) begin
                case (state)
                    HOLD: begin
                        scl_out <= 1'b0;
                        phase   <= 2'd0;
                        bit_cnt <= 3'd7;
                        if (start_i2c) state <= WRITE; //hold happen between writes
                    end
                    START:
                    case (phase)
                        2'd0: begin
                            scl_out <= 1'b1;
                            sda_out <= 1'b1;
                            phase   <= 2'd1;
                        end

                        2'd1: begin
                            sda_out <= 1'b0; //pull sda low while scl high to start
                            phase   <= 2'd2;
                        end

                        2'd2: begin
                            scl_out <= 1'b0; // pull scl low to prep
                            phase   <= 2'd0; // reset phase
                            state   <= WRITE;
                        end
                    endcase

                    WRITE:
                    case (phase)
                        2'd0: begin
                            scl_out <= 1'b0; // pull scl low to write
                            sda_out <= data_in [bit_cnt];
                            phase <= 2'd1;
                        end
                        2'd1: begin
                            scl_out <= 1'b1; //pull high for slave to read
                            phase <= 2'd2;
                        end
                        2'd2: begin
                            scl_out <= 1'b0;
                            phase <= 2'd0;
                            if (bit_cnt == 3'b0) begin 
                                state <= ACK;
                            end
                            else bit_cnt <= bit_cnt - 3'd1;
                        end
                    endcase

                    READ:
                    case (phase)
                        2'd0: begin
                            scl_out <= 1'b0;
                            sda_out <= 1'b1;
                            phase <= 2'd1;
                        end

                        2'd1: begin
                            scl_out <= 1'b1; //pull high for master to read
                            phase <= 2'd2;
                        end

                        2'd2: begin
                            data_out [bit_cnt] <= sda;
                            phase <= 2'd3;
                        end

                        2'd3: begin
                            scl_out <= 1'b0; //pull low to finish read 1 bit
                            phase <= 2'd0;
                            if (bit_cnt == 3'b0) begin 
                                state <= NACK;
                            end
                            else bit_cnt <= bit_cnt - 3'd1;
                        end
                    endcase
                    ACK:
                    case (phase)
                        2'd0: begin
                            scl_out <= 1'b0;
                            sda_out <= 1'b1; // release sda so that slave can ack
                            phase <= 2'd1;
                        end
                        2'd1: begin
                            scl_out <= 1'b1; // scl rises to read
                            phase <= 2'd2;
                        end
                        2'd2: begin
                            got_ack <= (sda == 1'b0);
                            phase <= 2'd3;
                        end
                        2'd3: begin
                            scl_out <= 1'b0;
                            phase <= 2'd0;
                            bit_cnt <= 3'd7;
                            if (!got_ack) state <= STOP;
                            else if (rw) state <= READ;
                            else if (no_stop) begin
                                done_status <= 1'b1;  
                                state <= HOLD;
                            end else state <= STOP;         // Final byte -> send STOP
                        end
                    endcase

                    NACK: begin
                        case (phase)
                            2'd0: begin
                                scl_out <= 1'b0;
                                sda_out <= 1'b1;
                                phase <= 2'd1;
                            end
                            2'd1: begin
                                scl_out <= 1'b1;
                                phase <= 2'd2;
                            end
                            2'd2: begin
                                scl_out <= 1'b1;
                                phase <= 2'd3;
                            end
                            2'd3: begin
                                scl_out <= 1'b0;
                                phase <= 2'd0;
                                state <= STOP;
                            end
                        endcase
                    end

                    STOP: begin
                        case (phase)
                            2'd0: begin
                                scl_out <= 1'b0;
                                sda_out <= 1'b0; // Ensure SDA starts low
                                phase <= 2'd1;
                            end
                            2'd1: begin
                                scl_out <= 1'b1; // Raise SCL high first
                                sda_out <= 1'b0;
                                phase <= 2'd2;
                            end
                            2'd2: begin
                                scl_out <= 1'b1;
                                sda_out <= 1'b1;
                                phase <= 2'd3;
                            end
                            2'd3: begin
                                phase <= 2'd0;
                                state <= IDLE;
                                done_status <= 1'b1;
                            end
                        endcase
                    end

                    default: state <= IDLE;
                endcase
            end
            end
    end

endmodule
