// Minimal Case 6: Parameterized Vector Element-wise Maximum Merge
// Given two length-N vectors v1 and v2 (each element ELEM_W bits wide),
// outputs v3 where v3[i] = max(v1[i], v2[i]) for every i in 0 .. N-1.
module min_vec_max_merge #(
    parameter N      = 4,
    parameter ELEM_W = 8
) (
    input  wire [N*ELEM_W-1:0] v1,
    input  wire [N*ELEM_W-1:0] v2,
    output wire [N*ELEM_W-1:0] v3
);
    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : gen_lane_max
            // [L1] Slice i-th unsigned element from input vectors v1 and v2
            wire [ELEM_W-1:0] elem1 = v1[i*ELEM_W +: ELEM_W];
            wire [ELEM_W-1:0] elem2 = v2[i*ELEM_W +: ELEM_W];

            // [L2] Single-element maximum sub-circuit
            wire [ELEM_W-1:0] elem_max = (elem1 >= elem2) ? elem1 : elem2;

            // [L3] Drive i-th element lane of output vector v3
            assign v3[i*ELEM_W +: ELEM_W] = elem_max;
        end
    endgenerate
endmodule
