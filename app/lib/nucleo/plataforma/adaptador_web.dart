import 'package:dio/browser.dart';
import 'package:dio/dio.dart';

/// En la web el refresh token vive en una cookie HttpOnly (Path=/api/auth):
/// el navegador la envía solo si la petición va con credenciales.
void configurarAdaptador(Dio dio) {
  dio.httpClientAdapter = BrowserHttpClientAdapter(withCredentials: true);
}
