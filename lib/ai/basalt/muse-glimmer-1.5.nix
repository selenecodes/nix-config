{mkAiModel}:
mkAiModel {
  name = "muse-glimmer-1.5:30b";
  providerModel = "jesdga/Muse-Glimmer-1.5-Basalt";
  displayName = "Muse Glimmer 1.5 30B";
  capabilities = {
    reasoning = true;
    toolCall = true;
  };
  # The model's native maximum. On the RTX 5090 the NVFP4 weights (14.6 GiB)
  # and the DFlash 2 drafter (1.74 GiB) leave room for one 1M-token
  # conversation in int8 KV (6.9 KiB per position, about 6.9 GiB).
  limits = {
    context = 1048576;
    output = 131072;
  };
  reasoningEfforts = ["xhigh" "high" "medium" "low"];
  basalt = {
    architecture = "museglimmer";
    file = "Muse-Glimmer-1.5-30B-NVFP4.basalt";
    revision = "cc9927ff66a17699b784c3840ca2537e61a841d3";
    sha256 = "81e22de281e86879333edc91f5a0b1c9e0bbd98c58f9a6da013921260cab385e";
    args = [
      # Weights are Meta's NVFP4 release as shipped. Basalt recommends int8 KV
      # for this model: it fits the full context, so NVFP4 KV would only trade
      # quality for room that is not needed.
      "--kv"
      "int8"
      "--max-running"
      "16"
      # Keep 4.5 GiB of the card free for the desktop and other programs; the
      # elastic KV pool for concurrent requests grows only up to this reserve.
      "--vram-reserve-mib"
      "4608"
    ];
  };
}
