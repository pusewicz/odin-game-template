struct Fragment_Input {
  float4 clip_position : SV_Position;
  float2 texel : TEXEL;
  float4 color : COLOR;
}

[[vk::binding(0, 2)]]
Sampler2D<float4> atlas;

[shader("fragment")]
float4 fragment_main(Fragment_Input input) : SV_Target0 {
  uint width;
  uint height;
  atlas.GetDimensions(width, height);
  return atlas.SampleLevel(input.texel / float2(width, height), 0.0) * input.color;
}
