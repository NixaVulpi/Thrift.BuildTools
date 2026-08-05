include "shared.thrift"

namespace netstd BuildToolsSmoke.Generated

enum EchoStatus {
  Unknown = 0,
  Accepted = 1
}

struct EchoRequest {
  1: required string message,
  2: optional i32 count,
  3: optional shared.RequestContext context
}

struct EchoResponse {
  1: required EchoStatus status,
  2: required string message
}

service EchoService {
  EchoResponse Echo(1: EchoRequest request),
  oneway void Notify(1: EchoRequest request)
}
