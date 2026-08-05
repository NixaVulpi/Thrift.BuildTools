using System.Threading;
using System.Threading.Tasks;
using BuildToolsSmoke.Generated;
using BuildToolsSmoke.Shared.Generated;

namespace Thrift.BuildTools.Smoke;

public static class ContractUsage
{
    public static EchoRequest CreateRequest()
    {
        return new EchoRequest("hello")
        {
            Count = 1,
            Context = new RequestContext("correlation-1"),
        };
    }

    public sealed class EchoHandler : EchoService.IAsync
    {
        public Task<EchoResponse> echoAsync(EchoRequest? request, CancellationToken cancellationToken = default)
        {
            return Task.FromResult(new EchoResponse(EchoStatus.Accepted, request?.Message ?? ""));
        }

        public Task notifyAsync(EchoRequest? request, CancellationToken cancellationToken = default)
        {
            return Task.CompletedTask;
        }
    }
}
