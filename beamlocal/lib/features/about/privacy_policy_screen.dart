import 'package:flutter/material.dart';

import '../../shared/widgets/swipe_back_wrapper.dart';
import 'legal_document_page.dart';

final class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const List<LegalDocumentSection> _sections = <LegalDocumentSection>[
    LegalDocumentSection(
      heading: LegalText('Overview', 'نظرة عامة', 'Présentation'),
      body: LegalText(
        'BeamLocal sends files directly from one phone to another nearby phone. It has no accounts, no ads and no analytics, and the developer does not receive your files or personal data.',
        'يرسل BeamLocal الملفات مباشرة من هاتف إلى هاتف قريب. لا توجد حسابات ولا إعلانات ولا أدوات تحليل، ولا يستلم المطوّر ملفاتك أو بياناتك الشخصية.',
        'BeamLocal envoie des fichiers directement d’un téléphone à un autre téléphone proche. Il n’y a ni compte, ni publicité, ni outil d’analyse, et le développeur ne reçoit ni vos fichiers ni vos données personnelles.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('How transfers work', 'كيف تتم عمليات النقل', 'Fonctionnement des transferts'),
      body: LegalText(
        'You choose the files, pair the two phones with a code or QR code, and the files go straight from one phone to the other. They are not uploaded to any server of ours. To find and connect to nearby phones, the app uses standard Android features (Bluetooth and Wi-Fi) together with Google Play services, which follow Google’s own privacy policy.',
        'تختار الملفات، ثم تُقرن الهاتفين برمز أو برمز QR، فتنتقل الملفات مباشرة من هاتف إلى الآخر. لا يتم رفعها إلى أي خادم تابع لنا. وللعثور على الهواتف القريبة والاتصال بها، يستخدم التطبيق ميزات Android القياسية (البلوتوث والواي فاي) مع خدمات Google Play، وهي تخضع لسياسة الخصوصية الخاصة بـ Google.',
        'Vous choisissez les fichiers, appairez les deux téléphones par code ou code QR, et les fichiers passent directement d’un téléphone à l’autre. Ils ne sont envoyés à aucun de nos serveurs. Pour trouver et joindre les téléphones proches, l’application utilise les fonctions standard d’Android (Bluetooth et Wi-Fi) avec les services Google Play, soumis à la politique de confidentialité de Google.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Information the app uses', 'المعلومات التي يستخدمها التطبيق', 'Informations utilisées par l’application'),
      body: LegalText(
        'So that nearby phones can recognize each other, the app shows your phone’s model name (for example “Redmi 8A”) to the phone you connect to. The name and size of each file you send are also shared with that phone only. The app does not collect your contacts, messages, location history or advertising ID.',
        'ليتعرف الهاتفان القريبان على بعضهما، يعرض التطبيق اسم طراز هاتفك (مثل «Redmi 8A») على الهاتف الذي تتصل به. ويُشارَك معه فقط اسم كل ملف ترسله وحجمه. لا يجمع التطبيق جهات اتصالك ولا رسائلك ولا سجل موقعك ولا معرّف الإعلانات.',
        'Pour que les téléphones proches se reconnaissent, l’application affiche le modèle de votre téléphone (par exemple « Redmi 8A ») au téléphone auquel vous vous connectez. Le nom et la taille de chaque fichier envoyé sont aussi partagés avec lui seul. L’application ne collecte ni vos contacts, ni vos messages, ni votre historique de position, ni votre identifiant publicitaire.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Permissions', 'الأذونات', 'Autorisations'),
      body: LegalText(
        'Photos, videos and audio: to show and select the files you choose to send. Camera: only to scan the pairing QR code. Bluetooth, nearby devices and Location: Android requires these to find and connect to nearby phones; the app does not read or store your location. Notifications: to show transfer progress, and the app keeps running while a transfer is in progress. Installed apps: to list the apps you can send as APK files. You can change permissions at any time in Android settings.',
        'الصور والفيديو والصوت: لعرض الملفات التي تختار إرسالها وتحديدها. الكاميرا: لمسح رمز QR للإقران فقط. البلوتوث والأجهزة القريبة والموقع: يشترطها Android للعثور على الهواتف القريبة والاتصال بها، ولا يقرأ التطبيق موقعك ولا يخزنه. الإشعارات: لعرض تقدم النقل، ويبقى التطبيق يعمل أثناء النقل. التطبيقات المثبتة: لعرض التطبيقات التي يمكنك إرسالها كملفات APK. يمكنك تغيير الأذونات في أي وقت من إعدادات Android.',
        'Photos, vidéos et audio : pour afficher et sélectionner les fichiers que vous choisissez d’envoyer. Caméra : uniquement pour scanner le code QR d’appairage. Bluetooth, appareils à proximité et position : Android les exige pour trouver et joindre les téléphones proches ; l’application ne lit ni ne conserve votre position. Notifications : pour afficher la progression, et l’application reste active pendant un transfert. Applications installées : pour lister les applications envoyables sous forme de fichiers APK. Vous pouvez modifier les autorisations à tout moment dans les paramètres Android.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Data on your device', 'البيانات على جهازك', 'Données sur votre appareil'),
      body: LegalText(
        'Your transfer history (the last 30 transfers: file name, size, time and direction) and your settings (language, theme, notifications) are stored only on your phone. Received files are saved in the BeamLocal folders inside Downloads, Pictures, Movies or Music. You can delete files in your file manager, clear the app’s data in Android settings, or uninstall the app to remove this data.',
        'يُخزَّن سجل النقل (آخر 30 عملية: اسم الملف وحجمه ووقته واتجاهه) وإعداداتك (اللغة والمظهر والإشعارات) على هاتفك فقط. تُحفظ الملفات المستلمة في مجلدات BeamLocal داخل التنزيلات أو الصور أو الأفلام أو الموسيقى. يمكنك حذف الملفات من مدير الملفات، أو مسح بيانات التطبيق من إعدادات Android، أو إلغاء تثبيت التطبيق لإزالة هذه البيانات.',
        'Votre historique des transferts (les 30 derniers : nom du fichier, taille, heure et sens) et vos réglages (langue, thème, notifications) sont conservés uniquement sur votre téléphone. Les fichiers reçus sont enregistrés dans les dossiers BeamLocal de Téléchargements, Images, Films ou Musique. Vous pouvez supprimer les fichiers depuis votre gestionnaire de fichiers, effacer les données de l’application dans les paramètres Android ou la désinstaller pour supprimer ces données.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Sharing', 'المشاركة', 'Partage'),
      body: LegalText(
        'We do not sell or share your data. Information leaves your phone only when you send a file to another phone you chose to connect to.',
        'لا نبيع بياناتك ولا نشاركها. لا تغادر المعلومات هاتفك إلا عندما ترسل ملفاً إلى هاتف آخر اخترت الاتصال به.',
        'Nous ne vendons ni ne partageons vos données. Les informations ne quittent votre téléphone que lorsque vous envoyez un fichier à un autre téléphone auquel vous avez choisi de vous connecter.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Children', 'الأطفال', 'Enfants'),
      body: LegalText(
        'BeamLocal is a general-purpose tool and is not directed at children. We do not knowingly collect personal data from children.',
        'BeamLocal أداة عامة وغير موجهة للأطفال. لا نجمع عن علم بيانات شخصية من الأطفال.',
        'BeamLocal est un outil généraliste qui ne s’adresse pas aux enfants. Nous ne collectons pas sciemment de données personnelles d’enfants.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Changes and contact', 'التغييرات والتواصل', 'Modifications et contact'),
      body: LegalText(
        'This policy may be updated when the app changes. Questions: beamlocal.app@outlook.sa',
        'قد تُحدَّث هذه السياسة عند تغيّر التطبيق. للاستفسار: beamlocal.app@outlook.sa',
        'Cette politique peut être mise à jour avec l’évolution de l’application. Questions : beamlocal.app@outlook.sa',
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) => const SwipeBackWrapper(
    child: LegalDocumentPage(
      title: LegalText('Privacy Policy', 'سياسة الخصوصية', 'Politique de confidentialité'),
      sections: _sections,
    ),
  );
}
