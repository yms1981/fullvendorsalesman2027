import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';

class PhoneServices {
  static const platform = MethodChannel('com.fvlogisticdrivers/sms');
  static const locationPlatform =
      MethodChannel('com.fvlogisticdrivers/location');

  /// Verifica si el servicio de ubicación está activo
  static Future<bool> isLocationServiceEnabled() async {
    try {
      final bool isEnabled =
          await locationPlatform.invokeMethod('isLocationServiceEnabled');
      return isEnabled;
    } on PlatformException catch (e) {
      debugPrint('Error al verificar el servicio de ubicación: ${e.message}');
      return false;
    }
  }

  /// Inicia el servicio de ubicación
  static Future<void> startLocationService() async {
    try {
      await locationPlatform.invokeMethod('startLocationService');
    } on PlatformException catch (e) {
      debugPrint('Error al iniciar el servicio de ubicación: ${e.message}');
      rethrow;
    }
  }

  /// Sends an SMS to the specified phone number
  /// [phoneNumber] The phone number to send the SMS to
  /// [message] The message content
  static Future<void> sendSMS(String phoneNumber, String message) async {
    final Uri smsUri =
        Uri.parse('sms:$phoneNumber?body=${Uri.encodeComponent(message)}');
    if (await canLaunchUrl(smsUri)) {
      await launchUrl(smsUri);
    } else {
      throw 'Could not launch SMS';
    }
  }

  /// Makes a phone call to the specified number
  /// [phoneNumber] The phone number to call
  static Future<void> makePhoneCall(String phoneNumber) async {
    final Uri phoneUri = Uri.parse('tel:$phoneNumber');
    if (await canLaunchUrl(phoneUri)) {
      await launchUrl(phoneUri);
    } else {
      throw 'Could not launch phone call';
    }
  }

  /// Opens WhatsApp with the specified phone number
  /// [phoneNumber] The phone number to open WhatsApp with
  /// [message] Optional message to pre-fill in WhatsApp
  static Future<void> openWhatsApp(String phoneNumber,
      {String? message}) async {
    // Remove any non-numeric characters from the phone number
    String cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');

    // Ensure the number has the correct format (add country code if needed)
    if (!cleanNumber.startsWith('+')) {
      cleanNumber = '+$cleanNumber';
    }

    final Uri whatsappUri = message != null
        ? Uri.parse(
            'https://wa.me/$cleanNumber?text=${Uri.encodeComponent(message)}')
        : Uri.parse('https://wa.me/$cleanNumber');

    if (await canLaunchUrl(whatsappUri)) {
      await launchUrl(whatsappUri);
    } else {
      throw 'Could not launch WhatsApp';
    }
  }

  /// Sends an SMS notification when the package is on its way
  /// [phoneNumber] The customer's phone number
  /// [customerName] The customer's name
  /// [orderNumber] The order number
  /// [trackingNumber] The tracking number
  /// [locale] The current locale
  static Future<void> sendSMSSalida(String phoneNumber, String customerName,
      String orderNumber, String trackingNumber, Locale locale) async {
    // await sendSMS(phoneNumber, message);
  }

  /// Sends an SMS notification when the package has arrived
  /// [phoneNumber] The customer's phone number
  /// [customerName] The customer's name
  /// [orderNumber] The order number
  /// [trackingNumber] The tracking number
  /// [locale] The current locale
  static Future<void> sendSMSLlegada(String phoneNumber, String customerName,
      String orderNumber, String trackingNumber, Locale locale) async {
    // await sendSMS(phoneNumber, message);
  }

  /// Sends an SMS notification when the package has been delivered
  /// [phoneNumber] The customer's phone number
  /// [customerName] The customer's name
  /// [orderNumber] The order number
  /// [trackingNumber] The tracking number
  /// [locale] The current locale
  static Future<void> sendSMSEntregada(String phoneNumber, String customerName,
      String orderNumber, String trackingNumber, Locale locale) async {
    // await sendSMS(phoneNumber, message);
  }
}
