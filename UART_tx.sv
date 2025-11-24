module UART_tx (


    input logic clk,
    input logic rst_n,
    input logic trmt, // asserted for 1 clock to initiate transmission
    input logic [7:0] tx_data,
    output logic TX,
    output logic tx_done
);

    logic load, shift, transmitting, set_done;
    logic [3:0] bit_cnt; // 4 bits to count up to 10 (1 start, 8 data, 1 stop)
    logic [12:0] baud_cnt; // 13 bits to count up to 5208 (for 9600 baud with 50MHz clock)


    /** start with state machine
    Inputs: clk, rst_n, trmt, bit_cnt
    Outputs: load, transmitting, set_done
    **/

    // only 2 states needed
    typedef enum logic {IDLE,ACTIVE} state_t;

    state_t current_state, next_state;

    // flop to store SM state
    always_ff @(posedge clk or negedge rst_n) begin
        if(!rst_n)
            current_state <= IDLE; // reset to idle state
        else
            current_state <= next_state; // move to next state
    end


    // watch out only 3 states so we absorb the unused state into the default case OR wildcard?
    always_comb begin

        next_state = IDLE; // default to reset i.e. IDLE
        load = 1'b0; // default outputs to 0
        transmitting = 1'b0;
        set_done = 1'b0;

        case(current_state)

            IDLE: if(trmt) begin
                // if trmt is asserted, go to active state and start loading (assert LOAD)
                load = 1'b1; // assert load to load all
                next_state = ACTIVE; // if trmt is asserted, go to active state and start loading
            end

            ACTIVE: begin
                // 2 scenarios, bit_cnt<10 i.e. we are NOT done or bit_cnt==10 i.e. DONE
                if(bit_cnt < 4'b1010) begin
                    transmitting = 1'b1; // we are still transmitting
                    next_state = ACTIVE; // stay in ACTIVE state
                end
                else begin
                    set_done = 1'b1; // we are done transmitting
                    next_state = IDLE; // go back to idle state
                end
            end

        endcase
    end

    // S-R flop for tx_done
    always_ff @(posedge clk or negedge rst_n) begin
        if(!rst_n)
            tx_done <= 1'b0; // reset to 0
        else begin
            if(set_done)
                tx_done <= 1'b1; // assert tx_done when set_done is asserted
            else if(load)
                tx_done <= 1'b0; // knock it down to 0 when load is asserted (new transmission)
            // implicit hold state
        end
    end


    // baud counter logic here, always_ff block encapsulating the flop and mux logic
    always_ff @(posedge clk) begin
        if(load|shift) begin
            // initialize baud counter to 0 when load|shift is asserted
            baud_cnt <= 0; // reset to 0
        end
        else if(transmitting)
                baud_cnt <= baud_cnt + 1'b1; // increment by 1
        // not transmitting, implicit hold value
    end

    // assert shift when baud counter hits 5208
    logic baud_flag;
    assign baud_flag = (baud_cnt == 13'd5208) ? 1'b1 : 1'b0;
    assign shift = (baud_flag) ? 1'b1 : 1'b0;

    // bit_cnt logic
    always_ff @(posedge clk) begin
        if(load)
            bit_cnt <= 4'h0; // reset to 0 when load is asserted
        else if(shift) // only increment when we are shifting
            bit_cnt <= bit_cnt + 1; // increment by 1
        // implied holding state here
    end


    logic [8:0] tx_shft_reg;

    // always_ff block for shift register that's 9 bits wise (1 start bit, 8 data bits followed by a 1)
    /** Has 3 modes: parallel load with the tx data and start bit, hold, shift (shifting in a 1)  **/

    // the shift register's mux works using 2 select bits which are {load,shift} coming in from the state machine
    // load = 1, shift = 0 -> parallel load
    // load = 0, shift = 0 -> hold
    // load = 0, shift = 1 -> shift (shifting in a 1)

    always_ff @(posedge clk or negedge rst_n) begin
        if(!rst_n)
            tx_shft_reg <= {9{1'b1}}; // idle state is high //TODO: check if this is correct?
        else begin
            if(load)
                tx_shft_reg <= {tx_data, 1'b0}; // parallel load with start bit (0), data bits
            else if(shift)
                tx_shft_reg <= {1'b1, tx_shft_reg[8:1]}; // shift right, shifting in a 1 (stop bit)
            // implied hold state here
        end
    end

    assign TX = tx_shft_reg[0];



endmodule