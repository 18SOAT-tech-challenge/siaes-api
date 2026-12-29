using Infrastructure.Database.DbContexts;
using Microsoft.Extensions.Diagnostics.HealthChecks;

namespace SIAES.API.HealthChecks;

/// <summary>
/// Verifica a conectividade ativa com o banco de dados PostgreSQL para a Readiness Probe do Kubernetes.
/// </summary>
public sealed class DatabaseHealthCheck(ApplicationDbContext dbContext) : IHealthCheck
{
    public async Task<HealthCheckResult> CheckHealthAsync(
        HealthCheckContext context,
        CancellationToken cancellationToken = default)
    {
        try
        {
            var canConnect = await dbContext.Database.CanConnectAsync(cancellationToken);
            return canConnect
                ? HealthCheckResult.Healthy("Conexão com PostgreSQL disponível.")
                : HealthCheckResult.Unhealthy("Não foi possível conectar ao PostgreSQL.");
        }
        catch (Exception ex)
        {
            return HealthCheckResult.Unhealthy("Falha ao verificar conectividade com PostgreSQL.", ex);
        }
    }
}
