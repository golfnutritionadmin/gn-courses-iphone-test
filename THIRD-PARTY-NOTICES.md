# Third-party notices

## R10Kit

- Project: https://github.com/OSSGolf/unofficial-r10-ios-sdk
- Pinned revision: `c89c89b1d8fc55129bc56f7dd0c6809dc1f1ec33`
- License: MIT
- Protocol ancestry: https://github.com/mholow/gsp-r10-adapter (MIT)

The R10Kit source is consumed as a Swift Package dependency; it is not copied into this repository. Retain the copyright and permission notice below in any redistribution of the SDK or substantial portions of it.

```text
MIT License

Copyright (c) 2026 OSSGolf and contributors

The protocol layer in this SDK is a Swift translation of work originally
published by Matthew Holowczak (mholow) at
https://github.com/mholow/gsp-r10-adapter, also under the MIT License.
The original copyright notice from that project is preserved below.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

Original mholow/gsp-r10-adapter copyright:

MIT License

Copyright (c) 2023 Matthew Holowczak

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## threeputt (ExPutt RG)

- Crate: https://crates.io/crates/threeputt
- Source: https://github.com/divotmaker/3putt
- Exact dependency version: `0.3.1`
- License option selected: MIT (the crate is dual-licensed MIT OR Apache-2.0).
- Use: consumed as a Rust dependency and called through the GNExPutt C ABI; upstream source is not copied into this repository.
- The upstream crate includes ExPutt RG discovery code, ZMTP 2.0 framing, session flow and putt values. This iOS app uses the TCP client and does not invoke the UDP broadcast discovery path. Its status is beta and hardware validation was against a single device/firmware version; validate with the user's own ExPutt RG before release.

## tenover and FlightHook

- tenover: https://github.com/divotmaker/10over — reviewed as a Garmin R10 protocol reference; not linked into the iOS app.
- FlightHook: https://github.com/divotmaker/flighthook — reviewed for device-adapter and routing architecture; no FlightHook source is copied or linked.
- The current iOS R10 adapter remains R10Kit; the current ExPutt adapter uses threeputt.

## Transitive Rust dependencies — release gate

The Rust crate's transitive dependencies are resolved by Cargo. A committed `Cargo.lock` and a complete machine-generated license inventory for every resolved transitive crate have not yet been reviewed. The direct dependency notices above are not a substitute for that full inventory. Complete and review the lockfile/license bundle before any external distribution or App Store submission.
