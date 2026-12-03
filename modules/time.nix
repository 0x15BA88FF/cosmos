{ mkFeature, ... }@args: mkFeature args {
  name = "time";
  system = _: {
    time.timeZone = "Africa/Accra";
  };
}
