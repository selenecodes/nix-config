{mkAiModel}:
mkAiModel {
  name = "qwen4:35b-a3b";
  providerModel = "jesdga/Qwen4-35B-A3B-Basalt";
  displayName = "Qwen 4 35B A3B";
  capabilities = {
    reasoning = true;
    toolCall = true;
  };
  limits = {
    context = 131072;
    output = 131072;
  };
  reasoningEfforts = ["xhigh" "high" "low" "off"];
  basalt = {
    file = "Qwen4-35B-A3B-NVFP4.basalt";
    revision = "5ce31031dfdbb3f7d3a1c04604162d2ec108caa8";
    sha256 = "40f7b2c0449eef1bc0d4002776a88d307df57a3ed9e11b0bddf198e9a153dee9";
    args = [
      "--kv"
      "int8"
      "--max-running"
      "16"
      # Leave VRAM for the desktop, as the previous serving configuration did.
      "--vram-reserve-mib"
      "6144"
    ];
  };
}
