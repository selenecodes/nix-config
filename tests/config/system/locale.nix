{forHosts}:
forHosts "all" ({config, ...}: {
  # This test tests time zone selection to ensure local schedules observe Dutch daylight saving time.
  testHostsUseAmsterdamTime = {
    expr = config.time.timeZone;
    expected = "Europe/Amsterdam";
  };
})
