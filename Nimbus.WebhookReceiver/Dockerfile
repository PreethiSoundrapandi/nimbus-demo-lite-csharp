FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY Directory.Build.props ./
COPY src/Nimbus.Shared/ src/Nimbus.Shared/
COPY src/Nimbus.WebhookReceiver/ src/Nimbus.WebhookReceiver/
RUN dotnet publish src/Nimbus.WebhookReceiver/Nimbus.WebhookReceiver.csproj -c Release -o /out /p:UseAppHost=false
FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /out .
ENV ASPNETCORE_URLS=http://0.0.0.0:8080
USER $APP_UID
EXPOSE 8080
ENTRYPOINT ["dotnet","Nimbus.WebhookReceiver.dll"]
