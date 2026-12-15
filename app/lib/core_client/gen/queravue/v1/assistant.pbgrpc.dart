// This is a generated file - do not edit.
//
// Generated from queravue/v1/assistant.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:grpc/service_api.dart' as $grpc;
import 'package:protobuf/protobuf.dart' as $pb;

import 'assistant.pb.dart' as $0;

export 'assistant.pb.dart';

/// AssistantService configures model providers and generates SQL or MQL from
/// cached schema context (ADR 0040). Offered when Hello lists assistant. Core
/// never runs a generated statement. Failures the user can act on are returned
/// in-band as AssistantError.
@$pb.GrpcServiceName('queravue.v1.AssistantService')
class AssistantServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  AssistantServiceClient(super.channel, {super.options, super.interceptors});

  /// ListProviders lists the configured providers. Keys never come back.
  $grpc.ResponseFuture<$0.ListProvidersResponse> listProviders(
    $0.ListProvidersRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listProviders, request, options: options);
  }

  /// SaveProvider creates or updates a provider and stores its key in the
  /// keychain under assistant/<provider-id>.
  $grpc.ResponseFuture<$0.SaveProviderResponse> saveProvider(
    $0.SaveProviderRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$saveProvider, request, options: options);
  }

  /// DeleteProvider removes a provider and its stored key.
  $grpc.ResponseFuture<$0.DeleteProviderResponse> deleteProvider(
    $0.DeleteProviderRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$deleteProvider, request, options: options);
  }

  /// TestProvider sends a minimal request to check the URL, key and model.
  $grpc.ResponseFuture<$0.TestProviderResponse> testProvider(
    $0.TestProviderRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$testProvider, request, options: options);
  }

  /// ListModels lists the models the provider's own models endpoint reports.
  $grpc.ResponseFuture<$0.ListModelsResponse> listModels(
    $0.ListModelsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listModels, request, options: options);
  }

  /// PreviewContext returns exactly what Generate would send for the same
  /// request, without any network call.
  $grpc.ResponseFuture<$0.PreviewContextResponse> previewContext(
    $0.PreviewContextRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$previewContext, request, options: options);
  }

  /// Generate sends one single-shot request and streams the reply. Cancelling
  /// the call cancels the provider request.
  $grpc.ResponseStream<$0.GenerateResponse> generate(
    $0.GenerateRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$generate, $async.Stream.fromIterable([request]),
        options: options);
  }

  // method descriptors

  static final _$listProviders =
      $grpc.ClientMethod<$0.ListProvidersRequest, $0.ListProvidersResponse>(
          '/queravue.v1.AssistantService/ListProviders',
          ($0.ListProvidersRequest value) => value.writeToBuffer(),
          $0.ListProvidersResponse.fromBuffer);
  static final _$saveProvider =
      $grpc.ClientMethod<$0.SaveProviderRequest, $0.SaveProviderResponse>(
          '/queravue.v1.AssistantService/SaveProvider',
          ($0.SaveProviderRequest value) => value.writeToBuffer(),
          $0.SaveProviderResponse.fromBuffer);
  static final _$deleteProvider =
      $grpc.ClientMethod<$0.DeleteProviderRequest, $0.DeleteProviderResponse>(
          '/queravue.v1.AssistantService/DeleteProvider',
          ($0.DeleteProviderRequest value) => value.writeToBuffer(),
          $0.DeleteProviderResponse.fromBuffer);
  static final _$testProvider =
      $grpc.ClientMethod<$0.TestProviderRequest, $0.TestProviderResponse>(
          '/queravue.v1.AssistantService/TestProvider',
          ($0.TestProviderRequest value) => value.writeToBuffer(),
          $0.TestProviderResponse.fromBuffer);
  static final _$listModels =
      $grpc.ClientMethod<$0.ListModelsRequest, $0.ListModelsResponse>(
          '/queravue.v1.AssistantService/ListModels',
          ($0.ListModelsRequest value) => value.writeToBuffer(),
          $0.ListModelsResponse.fromBuffer);
  static final _$previewContext =
      $grpc.ClientMethod<$0.PreviewContextRequest, $0.PreviewContextResponse>(
          '/queravue.v1.AssistantService/PreviewContext',
          ($0.PreviewContextRequest value) => value.writeToBuffer(),
          $0.PreviewContextResponse.fromBuffer);
  static final _$generate =
      $grpc.ClientMethod<$0.GenerateRequest, $0.GenerateResponse>(
          '/queravue.v1.AssistantService/Generate',
          ($0.GenerateRequest value) => value.writeToBuffer(),
          $0.GenerateResponse.fromBuffer);
}

@$pb.GrpcServiceName('queravue.v1.AssistantService')
abstract class AssistantServiceBase extends $grpc.Service {
  $core.String get $name => 'queravue.v1.AssistantService';

  AssistantServiceBase() {
    $addMethod(
        $grpc.ServiceMethod<$0.ListProvidersRequest, $0.ListProvidersResponse>(
            'ListProviders',
            listProviders_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.ListProvidersRequest.fromBuffer(value),
            ($0.ListProvidersResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.SaveProviderRequest, $0.SaveProviderResponse>(
            'SaveProvider',
            saveProvider_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.SaveProviderRequest.fromBuffer(value),
            ($0.SaveProviderResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.DeleteProviderRequest,
            $0.DeleteProviderResponse>(
        'DeleteProvider',
        deleteProvider_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.DeleteProviderRequest.fromBuffer(value),
        ($0.DeleteProviderResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.TestProviderRequest, $0.TestProviderResponse>(
            'TestProvider',
            testProvider_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.TestProviderRequest.fromBuffer(value),
            ($0.TestProviderResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ListModelsRequest, $0.ListModelsResponse>(
        'ListModels',
        listModels_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.ListModelsRequest.fromBuffer(value),
        ($0.ListModelsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.PreviewContextRequest,
            $0.PreviewContextResponse>(
        'PreviewContext',
        previewContext_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.PreviewContextRequest.fromBuffer(value),
        ($0.PreviewContextResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GenerateRequest, $0.GenerateResponse>(
        'Generate',
        generate_Pre,
        false,
        true,
        ($core.List<$core.int> value) => $0.GenerateRequest.fromBuffer(value),
        ($0.GenerateResponse value) => value.writeToBuffer()));
  }

  $async.Future<$0.ListProvidersResponse> listProviders_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.ListProvidersRequest> $request) async {
    return listProviders($call, await $request);
  }

  $async.Future<$0.ListProvidersResponse> listProviders(
      $grpc.ServiceCall call, $0.ListProvidersRequest request);

  $async.Future<$0.SaveProviderResponse> saveProvider_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.SaveProviderRequest> $request) async {
    return saveProvider($call, await $request);
  }

  $async.Future<$0.SaveProviderResponse> saveProvider(
      $grpc.ServiceCall call, $0.SaveProviderRequest request);

  $async.Future<$0.DeleteProviderResponse> deleteProvider_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.DeleteProviderRequest> $request) async {
    return deleteProvider($call, await $request);
  }

  $async.Future<$0.DeleteProviderResponse> deleteProvider(
      $grpc.ServiceCall call, $0.DeleteProviderRequest request);

  $async.Future<$0.TestProviderResponse> testProvider_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.TestProviderRequest> $request) async {
    return testProvider($call, await $request);
  }

  $async.Future<$0.TestProviderResponse> testProvider(
      $grpc.ServiceCall call, $0.TestProviderRequest request);

  $async.Future<$0.ListModelsResponse> listModels_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ListModelsRequest> $request) async {
    return listModels($call, await $request);
  }

  $async.Future<$0.ListModelsResponse> listModels(
      $grpc.ServiceCall call, $0.ListModelsRequest request);

  $async.Future<$0.PreviewContextResponse> previewContext_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.PreviewContextRequest> $request) async {
    return previewContext($call, await $request);
  }

  $async.Future<$0.PreviewContextResponse> previewContext(
      $grpc.ServiceCall call, $0.PreviewContextRequest request);

  $async.Stream<$0.GenerateResponse> generate_Pre($grpc.ServiceCall $call,
      $async.Future<$0.GenerateRequest> $request) async* {
    yield* generate($call, await $request);
  }

  $async.Stream<$0.GenerateResponse> generate(
      $grpc.ServiceCall call, $0.GenerateRequest request);
}
