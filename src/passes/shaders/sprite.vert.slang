struct View {
  float2 size;
}

struct Vertex_Input {
  float2 position : POSITION;
  float2 texel : TEXEL;
  float4 color : COLOR;
}

struct Vertex_Output {
  float4 clip_position : SV_Position;
  float2 texel : TEXEL;
  float4 color : COLOR;
}

[[vk::binding(0, 1)]]
ConstantBuffer<View> view;

[shader("vertex")]
Vertex_Output vertex_main(Vertex_Input input) {
  Vertex_Output output;
  output.clip_position = float4(input.position / view.size * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
  output.texel = input.texel;
  output.color = input.color;
  return output;
}
