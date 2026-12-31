{forHosts}:
forHosts "linux" ({config, ...}: {
  # This test tests audio compatibility to ensure 32-bit games and PulseAudio applications share the
  # server.
  testPipewireSupportsLegacyAudioClients = {
    expr = config.services.pipewire.alsa.support32Bit && config.services.pipewire.pulse.enable && config.security.rtkit.enable;
    expected = true;
  };
})
