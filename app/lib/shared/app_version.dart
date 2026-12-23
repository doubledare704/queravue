/// Set by the release build from the git tag (docs/releasing-macos.md).
const appVersion = String.fromEnvironment(
  'QUERAVUE_VERSION',
  defaultValue: '0.1.0',
);
