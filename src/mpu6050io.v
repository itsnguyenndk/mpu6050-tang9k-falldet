module mpu6050io (
    input clk,
    input btn_s1,
    input btn_s2,
    inout wire sda,
    inout wire scl,

    output reg signed [15:0] ax, ay, az,
    output data_ready
);
    wire rst_n;
    assign rst_n = btn_s1;

    //i2c communication declaration
    reg [7:0] I2C_DATA_IN;
    reg I2C_RW, I2C_START, I2C_NO_STOP;

    wire I2C_DONE_STATUS;
    wire [7:0] I2C_DATA_OUT;


    i2c_master i2c (
        .clk(clk),
        .btn_s1(btn_s1),
        .btn_s2(btn_s2),
        .start_i2c(I2C_START),
        .no_stop(I2C_NO_STOP),
        .data_in(I2C_DATA_IN),
        .data_out(I2C_DATA_OUT),
        .rw(I2C_RW),
        .done_status(I2C_DONE_STATUS),
        .sda(sda),
        .scl(scl)
    );

    localparam [3:0]
    IDLE = 0,
    MPU_PWR_UP = 1,
    MPU_SET_WRITE_SIG = 2,
    MPU_SET_PWR_WRITE_ADDR=3,
    MPU_SET_PWR_UP_DATA = 4,
    MPU_SET_CFG_WRITE_ADDR = 5,
    MPU_SET_CFG_WRITE_DATA = 6,
    MPU_SET_READ = 7,
    MPU_SET_READ_ADDR = 8,
    MPU_READ_DATA = 9;

    // 1 second power-up wait at 27mhz
    localparam [24:0] MPU_PWR_WAIT_MAX = 25'd27_000_000;
    reg [24:0] pwr_cnt;

    localparam [7:0] MPU_WRITE_ADDR = 8'hD0; // 0x68 + 0
    localparam [7:0] MPU_READ_ADDR = 8'hD1; // 

    reg [3:0] state;
    reg [2:0] write_stage; // 0: pwr write, 1: config write, 2: set read addr

    reg [2:0] byte_idx; // 0-> 5 for ax ay az

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            I2C_DATA_IN <= 8'b0;
            I2C_RW <= 1'b0;
            pwr_cnt <= 25'b0;
            write_stage <= 3'b0;
            byte_idx <= 3'd0;
            I2C_START <= 1'b0;
            I2C_NO_STOP <= 1'b0;
            data_ready <= 1'b0;
        end else if (state == IDLE) begin
            I2C_DATA_IN <= 8'b0;
            I2C_RW <= 1'b0;
            state <= MPU_PWR_UP;
        end else begin
            // How to communicate with the MPU 6050
            // 1. Write
            // The write cycle to the MPU 6050 is
            // Write signaling (MPU_SET_WRITE_SIG) 
            // -> Write the Address on the mpu you want to write (refer to data sheet)
            // -> write data to address
            // rinse and repeat
            // this code writes the power up, and configuration
            //
            // 2. Read
            // Read cycle:
            // Write signaling (MPU_SET_WRITE_SIG) 
            // -> Write the address you want to read to the MPU (refer to datasheet)
            // -> Write read signaling address (write MPU_READ_ADDR)
            // -> move the i2c to read mode, and start to read data from 0x3B -> 0x40


            data_ready <= 1'b0;
            case(state)
                MPU_PWR_UP: begin
                    if (pwr_cnt == MPU_PWR_WAIT_MAX) state <= MPU_SET_WRITE_SIG;
                    else pwr_cnt <= pwr_cnt + 25'd1;
                end

                MPU_SET_WRITE_SIG: begin
                    I2C_RW <= 1'b0;
                    I2C_START <= 1'b1;
                    I2C_NO_STOP <= 1'b1;
                    I2C_DATA_IN <= MPU_WRITE_ADDR;
                    if (I2C_DONE_STATUS) begin
                        case (write_stage)
                            3'd0: state <= MPU_SET_PWR_WRITE_ADDR;
                            3'd1: state <= MPU_SET_CFG_WRITE_ADDR;
                            3'd2: state <= MPU_SET_READ_ADDR;
                        endcase
                        
                        I2C_START <= 1'b0;
                    end
                end
                
                // power up
                MPU_SET_PWR_WRITE_ADDR: begin
                    I2C_START   <= 1'b1;
                    I2C_DATA_IN <= 8'h6B;
                    I2C_NO_STOP <= 1'b1;
                    if (I2C_DONE_STATUS) begin
                        I2C_START <= 1'b0;
                        state <= MPU_SET_PWR_UP_DATA;
                    end
                end

                MPU_SET_PWR_UP_DATA: begin
                    I2C_START <= 1'b1;
                    I2C_DATA_IN <= 8'b0; //set data to wake up
                    I2C_NO_STOP <= 1'b0;
                    if (I2C_DONE_STATUS) begin
                        I2C_START <= 1'b0;
                        state <= MPU_SET_WRITE_SIG;
                        write_stage <= 3'd1;
                    end
                end

                //set write config
                //this set the mpu 6050 sensitivity to plus minus 4g with 8192 LSB/g
                MPU_SET_CFG_WRITE_ADDR: begin
                    I2C_START <= 1'b1;
                    I2C_DATA_IN <= 8'h1C;
                    I2C_NO_STOP <= 1'b1;
                    if (I2C_DONE_STATUS) begin
                        I2C_START <= 1'b0;
                        state <= MPU_SET_CFG_WRITE_DATA;
                    end
                end

                MPU_SET_CFG_WRITE_DATA: begin
                    I2C_START <= 1'b1;
                    I2C_DATA_IN <= 8'b00001000; //plus minus 4g
                    I2C_NO_STOP <= 1'b0;
                    if (I2C_DONE_STATUS) begin
                        I2C_START <= 1'b0;
                        state <= MPU_SET_WRITE_SIG;
                        write_stage <= 3'd2;
                    end
                end

                //set read addr
                MPU_SET_READ_ADDR: begin
                    I2C_RW <= 1'b0;
                    I2C_START <= 1'b1;
                    I2C_DATA_IN <= 8'h3B + {5'b0, byte_idx};
                    I2C_NO_STOP <= 1'b0;
                    
                    if (I2C_DONE_STATUS) begin
                        I2C_START <= 1'b0;
                        state <= MPU_READ_DATA;
                    end
                end

                MPU_READ_DATA: begin
                    I2C_RW <= 1'b1;
                    I2C_START <= 1'b1;
                    I2C_DATA_IN <= MPU_READ_ADDR; //read signal
                    if (I2C_DONE_STATUS) begin
                        I2C_START <= 1'b0;
                        I2C_RW <= 1'b0; // prepare rw for next stage
                        case (byte_idx)
                            3'd0: ax[15:8] <= I2C_DATA_OUT;
                            3'd1: ax[7:0]  <= I2C_DATA_OUT;
                            3'd2: ay[15:8] <= I2C_DATA_OUT;
                            3'd3: ay[7:0]  <= I2C_DATA_OUT;
                            3'd4: az[15:8] <= I2C_DATA_OUT;
                            3'd5: az[7:0]  <= I2C_DATA_OUT;
                        endcase

                        if (byte_idx == 3'd5) begin
                            byte_idx <= 3'd0;
                            data_ready <= 1'b1; // ready for calculation
                        end
                        else byte_idx <= byte_idx + 3'd1;
                        state <= MPU_SET_WRITE_SIG;
                    end
                end
            endcase
        end
    end

endmodule
