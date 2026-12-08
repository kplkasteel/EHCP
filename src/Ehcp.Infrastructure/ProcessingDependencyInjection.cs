using Ehcp.Core;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace Ehcp.Infrastructure;

public static class ProcessingDependencyInjection
{
    public static IServiceCollection AddEhcpProcessingAdapters(
        this IServiceCollection services, IConfiguration configuration)
    {
        GraphSettings graph = configuration.GetSection("Processing:Graph").Get<GraphSettings>() ?? new();
        ExtractionSettings extraction = configuration.GetSection("Processing:Extraction").Get<ExtractionSettings>() ?? new();
        if (graph.Mailboxes.Count == 0 || graph.Mailboxes.Values.Any(string.IsNullOrWhiteSpace))
            throw new InvalidOperationException("Configure Processing:Graph:Mailboxes for mock email direction detection.");
        extraction.Mode = extraction.Mode.Trim().ToLowerInvariant();
        if (extraction.Mode is not ("mock" or "foundry"))
            throw new InvalidOperationException("Processing:Extraction:Mode must be 'mock' or 'foundry'.");
        bool useFoundry = extraction.Mode == "foundry";
        if (useFoundry && string.IsNullOrWhiteSpace(extraction.Foundry.ProjectEndpoint))
            throw new InvalidOperationException("Configure Processing:Extraction:Foundry:ProjectEndpoint when Mode is 'foundry'.");
        if (useFoundry && string.IsNullOrWhiteSpace(extraction.Foundry.ApiKey))
            throw new InvalidOperationException("Configure Processing:Extraction:Foundry:ApiKey when Mode is 'foundry'.");

        services.AddSingleton(graph);
        services.AddSingleton(extraction);
        services.AddScoped<ICaseLookup, CosmosCaseLookup>();
        services.AddScoped<IPendingEmailLookup, CosmosPendingEmailLookup>();
        services.AddHttpClient<IGraphAPIService, GraphAPIService>().ConfigurePrimaryHttpMessageHandler(CreateHandler);

        if (useFoundry)
        {
            services.AddSingleton(extraction.Foundry);
            services.AddHttpClient<FoundryEmailEntityExtractionService>().ConfigurePrimaryHttpMessageHandler(CreateHandler);
            services.AddScoped<IEmailEntityExtractionService, FoundryEmailEntityExtractionService>();
        }
        else
        {
            services.AddHttpClient<HttpEmailEntityExtractionService>().ConfigurePrimaryHttpMessageHandler(CreateHandler);
            services.AddScoped<IEmailEntityExtractionService, HttpEmailEntityExtractionService>();
        }
        return services;
    }

    private static HttpMessageHandler CreateHandler() => new HttpClientHandler { AllowAutoRedirect = false, UseProxy = false };
}
