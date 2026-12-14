# lean-dotnet-build

Reusable build image for LEAN C# strategies and brokerage plugins: Ubuntu 24.04
plus the .NET 10 SDK from packages.microsoft.com. Same environment the earlier
ad-hoc builds used, baked into an image so each build no longer reinstalls .NET.

## Build the image

```bash
cd /home/quran/projects/personal/lean-build-env
docker build -t lean-dotnet-build:ubuntu24.04 .
```

The default target (`warm`) also pre-populates the NuGet package cache with the
QuantConnect packages the projects in this workspace reference. For a smaller
image without the cache:

```bash
docker build --target sdk -t lean-dotnet-build:sdk-ubuntu24.04 .
```

## Use it

Mount the source read-only, mount an output directory at `/out`, and build.
Drop `-p:RestorePackagesPath=...`: pointing restore at a fresh directory
discards the image's warm NuGet cache.

### Strategy (PerpLongGrid)

Copy the sources into a writable directory inside the container first. A
read-only mount works as a source, but building in place fails on the stale
`obj/` files a previous build left behind.

```bash
mkdir -p .tmp/perplonggrid-build
docker run --rm \
  --mount type=bind,source=/home/quran/projects/personal/lean-ws/PerpLongGrid,target=/src/strategy,readonly \
  --mount type=bind,source="$PWD/.tmp/perplonggrid-build",target=/out \
  lean-dotnet-build:ubuntu24.04 bash -Eeuo pipefail -c '
    mkdir -p /build/strategy /out/release/algorithm
    cp /src/strategy/PerpLongGrid.csproj /src/strategy/Main.cs \
       /src/strategy/PerpLongGridAlgorithm.cs /build/strategy/
    dotnet build /build/strategy/PerpLongGrid.csproj \
      --configuration Release --nologo --verbosity minimal \
      --disable-build-servers -m:2 \
      -p:OutputPath=/out/release/algorithm/ \
      -p:CopyLocalLockFileAssemblies=true'
```

### Brokerage plugin (Lean.Brokerages.Binance)

The project compiles `..\..\Lean\Common\Properties\SharedAssemblyInfo.cs`, so
mount the LEAN checkout at the matching relative path.

```bash
mkdir -p .tmp/binance-brokerage-build
docker run --rm \
  --mount type=bind,source=/home/quran/projects/personal/Lean.Brokerages.Binance,target=/src/Lean.Brokerages.Binance,readonly \
  --mount type=bind,source=/home/quran/projects/personal/Lean,target=/build/Lean,readonly \
  --mount type=bind,source="$PWD/.tmp/binance-brokerage-build",target=/out \
  lean-dotnet-build:ubuntu24.04 bash -Eeuo pipefail -c '
    cp -a /src/Lean.Brokerages.Binance /build/Lean.Brokerages.Binance
    rm -rf /build/Lean.Brokerages.Binance/QuantConnect.BinanceBrokerage/obj \
           /build/Lean.Brokerages.Binance/QuantConnect.BinanceBrokerage/bin
    mkdir -p /out/release
    dotnet build /build/Lean.Brokerages.Binance/QuantConnect.BinanceBrokerage/QuantConnect.BinanceBrokerage.csproj \
      --configuration Release --nologo --verbosity minimal \
      --disable-build-servers -m:2 \
      -p:OutputPath=/out/release/'
```

## Notes

- Outputs land owned by root, mode 644. Readable and copyable from the host;
  changing ownership needs `sudo`.
- Restore still reaches nuget.org to resolve the floating `2.5.*` versions. The
  warm cache removes the downloads, not the network call, so builds are faster
  but not offline.
- A stale `obj/` directory in the source tree causes
  `CS0579 Duplicate TargetFrameworkAttribute` when intermediate output is
  redirected elsewhere. Building from a copy without `obj/` avoids it.
