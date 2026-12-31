import 'catalog.dart';

final windowsPolishTranslations = catalogFromRows(
  _rows.trim().split('\n').map((row) => row.split('|')).toList(),
);

const _rows = r'''
Copy description|Copiar descripción|Copiar descrição|Copier la description|विवरण कॉपी करें|Beschreibung kopieren
Windows controls|Controles de Windows|Controles do Windows|Commandes Windows|Windows नियंत्रण|Windows-Steuerung
Keyboard, interface size and background downloads on this PC.|Teclado, tamaño de interfaz y descargas en segundo plano en este PC.|Teclado, tamanho da interface e downloads em segundo plano neste PC.|Clavier, taille de l’interface et téléchargements en arrière-plan sur ce PC.|इस PC पर कीबोर्ड, इंटरफ़ेस आकार और बैकग्राउंड डाउनलोड।|Tastatur, Oberflächengröße und Hintergrunddownloads auf diesem PC.
Background downloads|Descargas en segundo plano|Downloads em segundo plano|Téléchargements en arrière-plan|बैकग्राउंड डाउनलोड|Hintergrunddownloads
Close to tray|Minimizar a la bandeja al cerrar|Fechar para a bandeja|Réduire dans la zone de notification à la fermeture|बंद करने पर ट्रे में रखें|Beim Schließen in den Infobereich
Search, Settings and navigation shortcuts work with TetoTV’s TV-style browsing.|Los atajos de búsqueda, ajustes y navegación funcionan con la interfaz estilo TV de TetoTV.|Os atalhos de busca, configurações e navegação funcionam na interface estilo TV do TetoTV.|Les raccourcis de recherche, réglages et navigation fonctionnent avec l’interface TV de TetoTV.|खोज, सेटिंग और नेविगेशन शॉर्टकट TetoTV के TV-शैली ब्राउज़िंग में काम करते हैं।|Such-, Einstellungs- und Navigationskürzel funktionieren in TetoTVs TV-Oberfläche.
Playback shortcuts work while watching on Windows. Text fields and open menus keep their normal keys.|Los atajos de reproducción funcionan al ver contenido en Windows. Los campos de texto y menús abiertos conservan sus teclas habituales.|Os atalhos de reprodução funcionam ao assistir no Windows. Campos de texto e menus abertos mantêm suas teclas normais.|Les raccourcis de lecture fonctionnent pendant le visionnage sous Windows. Les champs de texte et menus ouverts gardent leurs touches habituelles.|Windows पर वीडियो देखते समय प्लेबैक शॉर्टकट काम करते हैं। टेक्स्ट फ़ील्ड और खुले मेनू अपनी सामान्य कुंजियाँ रखते हैं।|Wiedergabekürzel funktionieren beim Anschauen unter Windows. Textfelder und offene Menüs behalten ihre normalen Tasten.
''';
