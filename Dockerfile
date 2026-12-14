# Build environment for LEAN C# strategies and brokerage plugins.
#
# Reproduces the ad-hoc environment used for earlier builds: Ubuntu 24.04 with
# the .NET 10 SDK from packages.microsoft.com, Release / net10.0.
#
# Two stages:
#   sdk  - Ubuntu 24.04 + .NET SDK 10 only. Small, no package cache.
#   warm - sdk plus a pre-populated NuGet cache holding the QuantConnect
#          packages that LEAN strategies and brokerage plugins reference.
#          This is the default target, so `docker build .` gives the fast one.
#
# Build the lean variant explicitly with:
#   docker build --target sdk -t lean-dotnet-build:sdk-ubuntu24.04 .

FROM ubuntu:24.04 AS sdk

# DOTNET_CLI_HOME keeps first-run CLI state out of the mounted source trees.
ENV DEBIAN_FRONTEND=noninteractive \
    DOTNET_CLI_TELEMETRY_OPTOUT=1 \
    DOTNET_NOLOGO=1 \
    DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1 \
    NUGET_XMLDOC_MODE=skip \
    DOTNET_CLI_HOME=/tmp/dotnet-cli-home

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git \
 && curl -fsSLo /tmp/packages-microsoft-prod.deb https://packages.microsoft.com/config/ubuntu/24.04/packages-microsoft-prod.deb \
 && dpkg -i /tmp/packages-microsoft-prod.deb \
 && rm /tmp/packages-microsoft-prod.deb \
 && apt-get update \
 && apt-get install -y --no-install-recommends dotnet-sdk-10.0 \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /build

FROM sdk AS warm

# Warm the NuGet global packages folder so `dotnet restore` in a container
# reuses downloaded packages instead of fetching them again. Restore still
# contacts nuget.org to resolve the floating 2.5.* versions, so builds are not
# offline, they just skip the large downloads.
#
# The package list mirrors what the projects in this workspace reference:
# PerpLongGrid.csproj (QuantConnect.Lean, QuantConnect.DataSource.Libraries)
# and QuantConnect.BinanceBrokerage.csproj (QuantConnect.Brokerages, Newtonsoft.Json).
RUN mkdir -p /tmp/nuget-warmup \
 && printf '%s\n' \
      '<Project Sdk="Microsoft.NET.Sdk">' \
      '  <PropertyGroup>' \
      '    <TargetFramework>net10.0</TargetFramework>' \
      '  </PropertyGroup>' \
      '  <ItemGroup>' \
      '    <PackageReference Include="QuantConnect.Lean" Version="2.5.*" />' \
      '    <PackageReference Include="QuantConnect.DataSource.Libraries" Version="2.5.*" />' \
      '    <PackageReference Include="QuantConnect.Brokerages" Version="2.5.*" />' \
      '    <PackageReference Include="Newtonsoft.Json" Version="13.0.2" />' \
      '  </ItemGroup>' \
      '</Project>' \
      > /tmp/nuget-warmup/Warmup.csproj \
 && dotnet restore /tmp/nuget-warmup/Warmup.csproj \
 && rm -rf /tmp/nuget-warmup
