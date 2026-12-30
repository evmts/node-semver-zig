# Release notes

## 0.1.0

- Extract a version from a label using the default string coercion rules of npm semver 7.7.3.
- Validate a normalized release core and compare its three numeric components.
- Inspect a batch of labels and compare each with one optional release threshold from the command line.

This is the first release. Existing npm callers can compare results offline and remove the checkout to end the trial. There is no installation step or persistent data.
