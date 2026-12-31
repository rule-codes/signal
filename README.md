# signal

Use this package when you hold a stretch of samples taken at a steady rate: a sound, a sensor trace, anything measured tick by tick on one or more channels.

Class: atom.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €2,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/signal", branch: "main")`
- `.product(name: "Signal", package: "signal")`

Module `Tagged` here has the same name as the one of pointfreeco/swift-tagged; to use both, write:

`.product(name: "Tagged", package: "swift-tagged", moduleAliases: ["Tagged": "PointFreeTagged"])`

## Products

- `Signal` (library)

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Signal

- `Signal` (struct)
- `Signal.Bus` (struct)
- `Signal.Chroma` (struct)
- `Signal.Correlation` (struct)
- `Signal.Decibel` (struct)
- `Signal.Error` (enum)
- `Signal.Extent` (enum)
- `Signal.Filter` (enum)
- `Signal.Gain` (struct)
- `Signal.Intonation` (struct)
- `Signal.Mix` (struct)
- `Signal.Pan` (struct)
- `Signal.Partial` (struct)
- `Signal.Partial.Glide` (struct)
- `Signal.Room` (struct)
- `Signal.Slips` (struct)
- `Signal.Spectrogram` (struct)
- `Signal.Spectrum` (struct)
- `Signal.Spectrum.Peak` (struct)
- `Signal.Spectrum.Series` (struct)
- `Signal.Unrest` (struct)
- `Signal.Vibrato` (struct)
- `Signal.Window` (enum)
