FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY Directory.Build.props ./
COPY src/Nimbus.LegacyCore/ src/Nimbus.LegacyCore/
RUN dotnet publish src/Nimbus.LegacyCore/Nimbus.LegacyCore.csproj -c Release -o /out /p:UseAppHost=false
FROM mcr.microsoft.com/dotnet/runtime:10.0
WORKDIR /app
COPY --from=build /out .
ENTRYPOINT ["dotnet","Nimbus.LegacyCore.dll"]
