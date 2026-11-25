import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';

import '../Models/CatalogLink_Model.dart';
import '../Models/LoginDataModel.dart';
import '../Models/User.dart';
import '../application/globalVariables.dart';
import '../db/shared_pref.dart';

/// Construye el HTML del email de catálogo (plantilla moderna FullVendor).
class CatalogMessageHelper {
  static User? currentSeller() {
    final profile = GlobalVariables().profile;
    if (profile != null) return profile;
    try {
      final raw = fullvendorsalesmanSharedPref.instance.userInfo;
      if (raw.isEmpty) return null;
      return LoginDataModel.fromJson(jsonDecode(raw) as Map<String, dynamic>)
          .user;
    } catch (_) {
      return null;
    }
  }

  static String? currentCompanyName() {
    try {
      final raw = fullvendorsalesmanSharedPref.instance.userInfo;
      if (raw.isEmpty) return null;
      final login =
          LoginDataModel.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      final companies = login.companies;
      if (companies == null || companies.isEmpty) return null;
      return companies.first.name?.trim();
    } catch (_) {
      return null;
    }
  }

  static String formatValidUntil(String? isoDate) {
    if (isoDate == null || isoDate.trim().isEmpty) return '';
    try {
      final dt = DateTime.parse(isoDate).toLocal();
      return DateFormat('MMM-dd-yyyy', 'en_US').format(dt);
    } catch (_) {
      return isoDate;
    }
  }

  static String _esc(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
  }

  /// HTML moderno para Telecom Email (isHTML: true).
  /// Usa el idioma activo de la app vía easy_localization.
  static String buildCatalogEmailHtml({
    required String customerName,
    required CatalogLinkResult catalog,
    User? seller,
    String? companyName,
  }) {
    final link = catalog.link?.trim() ?? '';
    final safeLink = _esc(link);
    final safeName = _esc(customerName.trim().isEmpty ? '—' : customerName.trim());
    final sellerUser = seller ?? currentSeller();
    final sellerName = (sellerUser?.name ?? '').trim();
    final sellerPhone =
        (sellerUser?.cellphone ?? sellerUser?.phone ?? '').trim();
    final sellerEmail = (sellerUser?.email ?? '').trim();
    final validUntil = formatValidUntil(catalog.expirationDate);
    final company =
        (companyName ?? currentCompanyName() ?? 'FullVendor').trim();

    // Textos i18n (idioma de la app)
    final tEyebrow = 'catalog_email_eyebrow'.tr();
    final tTitle = 'catalog_email_title'.tr();
    final tIntro = 'catalog_email_intro'.tr(args: [safeName]);
    final tViewBtn = 'catalog_email_view_button'.tr();
    final tCopyBtn = 'catalog_email_copy_button'.tr();
    final tCopyHint = 'catalog_email_copy_hint'.tr();
    final tFeat1Title = 'catalog_email_feat1_title'.tr();
    final tFeat1Sub = 'catalog_email_feat1_sub'.tr();
    final tFeat2Title = 'catalog_email_feat2_title'.tr();
    final tFeat2Sub = 'catalog_email_feat2_sub'.tr();
    final tFeat3Title = 'catalog_email_feat3_title'.tr();
    final tFeat3Sub = 'catalog_email_feat3_sub'.tr();
    final tSeller = 'catalog_email_seller'.tr();
    final tPhone = 'catalog_email_phone'.tr();
    final tEmail = 'catalog_email_email'.tr();
    final tValidUntil = 'catalog_email_valid_until'.tr();
    final tFooterSent = 'catalog_email_footer_sent'.tr();
    final tFooterAuto = 'catalog_email_footer_auto'.tr();
    final tTagline = 'catalog_email_tagline'.tr();
    final tCardCategory = 'catalog_email_card_category'.tr();
    final tCardTitle = 'catalog_email_card_title'.tr();
    final tCardDesc = 'catalog_email_card_desc'.tr();

    final sellerRows = StringBuffer();
    if (sellerName.isNotEmpty ||
        sellerPhone.isNotEmpty ||
        sellerEmail.isNotEmpty) {
      sellerRows.writeln('''
<tr><td style="padding:20px 28px 0 28px;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#F7F8FA;border-radius:12px;">
    <tr><td style="padding:16px 18px;">
''');
      if (sellerName.isNotEmpty) {
        sellerRows.writeln(
          '<p style="margin:0 0 6px 0;font-size:14px;color:#1F2937;">'
          '<span style="color:#6B7280;">$tSeller:</span> '
          '<strong>${_esc(sellerName)}</strong></p>',
        );
      }
      if (sellerPhone.isNotEmpty) {
        sellerRows.writeln(
          '<p style="margin:0 0 6px 0;font-size:14px;color:#1F2937;">'
          '<span style="color:#6B7280;">$tPhone:</span> ${_esc(sellerPhone)}</p>',
        );
      }
      if (sellerEmail.isNotEmpty) {
        sellerRows.writeln(
          '<p style="margin:0;font-size:14px;color:#1F2937;">'
          '<span style="color:#6B7280;">$tEmail:</span> '
          '<a href="mailto:${_esc(sellerEmail)}" style="color:#DC2626;text-decoration:none;">'
          '${_esc(sellerEmail)}</a></p>',
        );
      }
      sellerRows.writeln('</td></tr></table></td></tr>');
    }

    final validRow = validUntil.isEmpty
        ? ''
        : '''
<tr><td style="padding:14px 28px 0 28px;">
  <p style="margin:0;font-size:13px;color:#4B5563;">
    <strong style="color:#111827;">$tValidUntil:</strong> ${_esc(validUntil)}
  </p>
</td></tr>
''';

    // Email HTML table-based (compatible con Gmail/Outlook)
    return '''
<!DOCTYPE html>
<html lang="${_esc(Intl.defaultLocale ?? 'en')}">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>FullVendor</title>
</head>
<body style="margin:0;padding:0;background:#E8EAED;font-family:Arial,Helvetica,sans-serif;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#E8EAED;padding:24px 12px;">
    <tr>
      <td align="center">
        <table role="presentation" width="600" cellpadding="0" cellspacing="0" style="max-width:600px;width:100%;background:#FFFFFF;border-radius:16px;overflow:hidden;box-shadow:0 8px 24px rgba(15,23,42,0.08);">

          <!-- Header -->
          <tr>
            <td style="background:#0E131F;padding:28px 24px;text-align:center;">
              <div style="font-size:26px;letter-spacing:1px;line-height:1.1;">
                <span style="color:#FFFFFF;font-weight:800;">FULL</span><span style="color:#DC2626;font-weight:800;">VENDOR</span>
              </div>
              <div style="margin-top:8px;color:#D1D5DB;font-size:11px;letter-spacing:2px;text-transform:uppercase;">
                $tTagline
              </div>
            </td>
          </tr>

          <!-- Intro -->
          <tr>
            <td style="padding:32px 28px 8px 28px;">
              <p style="margin:0 0 10px 0;color:#DC2626;font-size:12px;font-weight:700;letter-spacing:1.5px;text-transform:uppercase;">
                $tEyebrow
              </p>
              <h1 style="margin:0 0 14px 0;color:#0E131F;font-size:24px;line-height:1.3;font-weight:800;">
                $tTitle
              </h1>
              <p style="margin:0;color:#4B5563;font-size:15px;line-height:1.6;">
                $tIntro
              </p>
            </td>
          </tr>

          <!-- Card CTA -->
          <tr>
            <td style="padding:22px 28px 8px 28px;">
              <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="border:1px solid #E5E7EB;border-radius:14px;background:#FFFFFF;">
                <tr>
                  <td style="padding:22px 20px;text-align:center;">
                    <p style="margin:0 0 6px 0;color:#DC2626;font-size:11px;font-weight:700;letter-spacing:1px;text-transform:uppercase;">
                      $tCardCategory
                    </p>
                    <p style="margin:0 0 8px 0;color:#111827;font-size:18px;font-weight:800;">
                      $tCardTitle
                    </p>
                    <p style="margin:0 0 20px 0;color:#6B7280;font-size:13px;line-height:1.5;">
                      $tCardDesc
                    </p>

                    <!-- Botón principal: Ver catálogo -->
                    <table role="presentation" cellpadding="0" cellspacing="0" style="margin:0 auto 12px auto;">
                      <tr>
                        <td align="center" bgcolor="#DC2626" style="border-radius:10px;">
                          <a href="$safeLink" target="_blank"
                             style="display:inline-block;padding:14px 28px;font-size:15px;font-weight:700;color:#FFFFFF;text-decoration:none;border-radius:10px;">
                            $tViewBtn
                          </a>
                        </td>
                      </tr>
                    </table>

                    <!-- Botón secundario: Copiar el link (misma URL; si Gmail bloquea botones, usar el texto de abajo) -->
                    <table role="presentation" cellpadding="0" cellspacing="0" style="margin:0 auto 16px auto;">
                      <tr>
                        <td align="center" bgcolor="#FFFFFF" style="border-radius:10px;border:2px solid #DC2626;">
                          <a href="$safeLink" target="_blank"
                             style="display:inline-block;padding:12px 24px;font-size:14px;font-weight:700;color:#DC2626;text-decoration:none;border-radius:10px;">
                            $tCopyBtn
                          </a>
                        </td>
                      </tr>
                    </table>

                    <p style="margin:0 0 8px 0;color:#6B7280;font-size:12px;">
                      $tCopyHint
                    </p>
                    <div style="background:#F3F4F6;border:1px dashed #D1D5DB;border-radius:8px;padding:12px;word-break:break-all;font-size:12px;color:#1F2937;font-family:Consolas,Monaco,monospace;text-align:left;">
                      $safeLink
                    </div>
                  </td>
                </tr>
              </table>
            </td>
          </tr>

          <!-- Features -->
          <tr>
            <td style="padding:22px 28px 8px 28px;">
              <table role="presentation" width="100%" cellpadding="0" cellspacing="0">
                <tr>
                  <td width="33%" valign="top" style="padding:8px;text-align:center;">
                    <div style="width:36px;height:36px;line-height:36px;margin:0 auto 8px auto;background:#FEE2E2;border-radius:10px;color:#DC2626;font-weight:800;">▣</div>
                    <p style="margin:0 0 4px 0;font-size:13px;font-weight:700;color:#111827;">$tFeat1Title</p>
                    <p style="margin:0;font-size:12px;color:#6B7280;">$tFeat1Sub</p>
                  </td>
                  <td width="33%" valign="top" style="padding:8px;text-align:center;">
                    <div style="width:36px;height:36px;line-height:36px;margin:0 auto 8px auto;background:#FEE2E2;border-radius:10px;color:#DC2626;font-weight:800;">✓</div>
                    <p style="margin:0 0 4px 0;font-size:13px;font-weight:700;color:#111827;">$tFeat2Title</p>
                    <p style="margin:0;font-size:12px;color:#6B7280;">$tFeat2Sub</p>
                  </td>
                  <td width="33%" valign="top" style="padding:8px;text-align:center;">
                    <div style="width:36px;height:36px;line-height:36px;margin:0 auto 8px auto;background:#FEE2E2;border-radius:10px;color:#DC2626;font-weight:800;">→</div>
                    <p style="margin:0 0 4px 0;font-size:13px;font-weight:700;color:#111827;">$tFeat3Title</p>
                    <p style="margin:0;font-size:12px;color:#6B7280;">$tFeat3Sub</p>
                  </td>
                </tr>
              </table>
            </td>
          </tr>

          $sellerRows
          $validRow

          <!-- Footer -->
          <tr>
            <td style="padding:28px 24px;background:#0E131F;text-align:center;">
              <p style="margin:0 0 6px 0;color:#FFFFFF;font-size:14px;font-weight:700;">
                ${_esc(company)}
              </p>
              <p style="margin:0 0 10px 0;color:#9CA3AF;font-size:12px;">
                $tFooterSent
              </p>
              <p style="margin:0;color:#6B7280;font-size:11px;line-height:1.5;">
                $tFooterAuto
              </p>
            </td>
          </tr>

        </table>
      </td>
    </tr>
  </table>
</body>
</html>
''';
  }

  /// Texto plano para WhatsApp con el link del catálogo (idioma de la app).
  static String buildCatalogWhatsAppText({
    required String customerName,
    required CatalogLinkResult catalog,
  }) {
    final link = catalog.link?.trim() ?? '';
    final validUntil = formatValidUntil(catalog.expirationDate);
    final name = customerName.trim().isEmpty ? '—' : customerName.trim();

    final buffer = StringBuffer()
      ..writeln('catalog_email_intro'.tr(args: [name]))
      ..writeln()
      ..writeln(link)
      ..writeln()
      ..writeln('thank_you'.tr());
    if (validUntil.isNotEmpty) {
      buffer.writeln(
        '${'catalog_email_valid_until'.tr()}: $validUntil',
      );
    }
    return buffer.toString().trim();
  }
}
