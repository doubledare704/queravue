import 'dart:io';

import 'package:grpc/grpc.dart' show GrpcError;

import '../features/connections/domain/cancellation.dart';
import 'gen/queravue/v1/gridfs.pb.dart';
import 'grpc_stream.dart';

export 'grpc_stream.dart' show CoreEndpoint, decodeGrpcMessage;

Future<UploadResponse> uploadGridFs(
  InternetAddress address,
  String token,
  Stream<UploadRequest> requests,
  CancellationToken cancel, {
  int port = 0,
  Duration connectTimeout = const Duration(seconds: 2),
  Duration idleTimeout = const Duration(seconds: 30),
}) async {
  final response = await clientStreamingGrpcCall<UploadRequest, UploadResponse>(
    address: address,
    token: token,
    path: '/queravue.v1.GridFsService/Upload',
    requests: requests,
    decode: UploadResponse.fromBuffer,
    cancel: cancel,
    label: 'GridFS upload',
    port: port,
    connectTimeout: connectTimeout,
    idleTimeout: idleTimeout,
  );
  if (!response.hasFile() && !response.hasError()) {
    throw const GrpcError.internal('Missing GridFS upload response');
  }
  return response;
}
