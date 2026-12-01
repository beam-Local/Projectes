import 'package:flutter/material.dart';

import '../../shared/widgets/swipe_back_wrapper.dart';
import 'legal_document_page.dart';

final class TermsOfServiceScreen extends StatelessWidget {
  const TermsOfServiceScreen({super.key});

  static const List<LegalDocumentSection> _sections = <LegalDocumentSection>[
    LegalDocumentSection(
      heading: LegalText('Using BeamLocal', 'استخدام BeamLocal', 'Utilisation de BeamLocal'),
      body: LegalText(
        'BeamLocal lets you send and receive files between nearby phones. By using it, you agree to use it lawfully and in line with these terms and the rules that apply where you live.',
        'يتيح لك BeamLocal إرسال الملفات واستقبالها بين الهواتف القريبة. باستخدامه، توافق على استخدامه بطريقة قانونية ووفق هذه الشروط والأنظمة المعمول بها في منطقتك.',
        'BeamLocal vous permet d’envoyer et de recevoir des fichiers entre téléphones proches. En l’utilisant, vous acceptez de le faire conformément à la loi, aux présentes conditions et aux règles applicables dans votre région.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Your files', 'ملفاتك', 'Vos fichiers'),
      body: LegalText(
        'You are responsible for the files you send or accept, and for having the right to share them. Do not use the app to share unlawful content or to violate another person’s rights or privacy. Only accept files from people you trust.',
        'أنت مسؤول عن الملفات التي ترسلها أو تقبلها وعن امتلاكك الحق في مشاركتها. لا تستخدم التطبيق لمشاركة محتوى غير قانوني أو لانتهاك حقوق الآخرين أو خصوصيتهم. اقبل الملفات من الأشخاص الذين تثق بهم فقط.',
        'Vous êtes responsable des fichiers que vous envoyez ou acceptez et du droit de les partager. N’utilisez pas l’application pour partager un contenu illégal ou porter atteinte aux droits ou à la vie privée d’autrui. N’acceptez que des fichiers de personnes de confiance.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Receiving files', 'استقبال الملفات', 'Réception de fichiers'),
      body: LegalText(
        'Received files are saved on your phone as they were sent. Check files before opening them, especially app installers (APK), which can harm your device. BeamLocal cannot judge whether a file is safe.',
        'تُحفظ الملفات المستلمة على هاتفك كما أُرسلت. افحص الملفات قبل فتحها، خصوصاً ملفات تثبيت التطبيقات (APK) التي قد تضر بجهازك. لا يستطيع BeamLocal الحكم على سلامة الملف.',
        'Les fichiers reçus sont enregistrés sur votre téléphone tels qu’ils ont été envoyés. Vérifiez-les avant de les ouvrir, surtout les installateurs d’applications (APK), qui peuvent nuire à votre appareil. BeamLocal ne peut pas juger si un fichier est sûr.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Sending apps (APK)', 'إرسال التطبيقات (APK)', 'Envoi d’applications (APK)'),
      body: LegalText(
        'You can send some installed apps as APK files. Apps made of several APK files (split APKs) cannot be sent, and a copied app may not work on a different phone. Only share apps you are allowed to share.',
        'يمكنك إرسال بعض التطبيقات المثبتة كملفات APK. التطبيقات المكوّنة من عدة ملفات APK (split APK) لا يمكن إرسالها، وقد لا يعمل التطبيق المنسوخ على هاتف مختلف. شارك فقط التطبيقات المسموح لك بمشاركتها.',
        'Vous pouvez envoyer certaines applications installées sous forme de fichiers APK. Les applications composées de plusieurs fichiers APK (split APK) ne peuvent pas être envoyées, et une application copiée peut ne pas fonctionner sur un autre téléphone. Ne partagez que les applications que vous avez le droit de partager.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Availability and changes', 'التوفر والتغييرات', 'Disponibilité et évolutions'),
      body: LegalText(
        'The app is provided as available. Transfers can fail because of distance, battery, Bluetooth or Wi-Fi limits or other device conditions. Features may change or be removed.',
        'يُقدَّم التطبيق بحسب التوفر. قد تفشل عمليات النقل بسبب المسافة أو البطارية أو حدود البلوتوث أو الواي فاي أو ظروف الجهاز الأخرى. قد تتغير الميزات أو تُزال.',
        'L’application est fournie selon sa disponibilité. Un transfert peut échouer à cause de la distance, de la batterie, des limites du Bluetooth ou du Wi-Fi ou d’autres conditions de l’appareil. Les fonctionnalités peuvent évoluer ou être retirées.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('No warranty', 'عدم الضمان', 'Absence de garantie'),
      body: LegalText(
        'To the extent allowed by law, no guarantee is made that every feature will work with every device or that every transfer will succeed. Verify important files before relying on them.',
        'بالقدر الذي يسمح به القانون، لا يوجد ضمان بعمل كل ميزة مع كل جهاز أو بنجاح كل عملية نقل. تحقّق من الملفات المهمة قبل الاعتماد عليها.',
        'Dans la mesure permise par la loi, aucune garantie n’est donnée quant au fonctionnement de chaque fonctionnalité sur tous les appareils ni quant à la réussite de chaque transfert. Vérifiez les fichiers importants avant de vous y fier.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Limitation of liability', 'حدود المسؤولية', 'Limitation de responsabilité'),
      body: LegalText(
        'To the extent allowed by law, BeamLocal and its maintainers are not responsible for loss caused by sending or accepting the wrong files, device or storage failures, or use that breaches these terms. Nothing here limits rights that cannot legally be limited.',
        'بالقدر الذي يسمح به القانون، لا يتحمل BeamLocal والقائمون على صيانته مسؤولية الخسائر الناتجة عن إرسال أو قبول ملفات غير صحيحة أو أعطال الجهاز أو التخزين أو الاستخدام المخالف لهذه الشروط. لا ينتقص ذلك من الحقوق التي لا يجوز تقييدها قانوناً.',
        'Dans la mesure permise par la loi, BeamLocal et ses responsables ne sont pas responsables des pertes dues à l’envoi ou à l’acceptation de fichiers incorrects, aux défaillances d’appareils ou de stockage, ou à une utilisation contraire aux présentes conditions. Rien ici ne limite les droits qui ne peuvent légalement être restreints.',
      ),
    ),
    LegalDocumentSection(
      heading: LegalText('Changes to these terms', 'تغيير هذه الشروط', 'Modification des conditions'),
      body: LegalText(
        'These terms may be updated when the app changes. Continued use after an update means you accept the revised terms. Questions: beamlocal.app@outlook.sa',
        'قد تُحدَّث هذه الشروط عند تغيّر التطبيق. استمرارك في الاستخدام بعد التحديث يعني قبولك للشروط المعدّلة. للاستفسار: beamlocal.app@outlook.sa',
        'Ces conditions peuvent être mises à jour avec l’évolution de l’application. La poursuite de l’utilisation après une mise à jour vaut acceptation des conditions révisées. Questions : beamlocal.app@outlook.sa',
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) => const SwipeBackWrapper(
    child: LegalDocumentPage(
      title: LegalText('Terms of Service', 'شروط الخدمة', 'Conditions d’utilisation'),
      sections: _sections,
    ),
  );
}
