import 'catalog.dart';

final serviceHealthTranslations = catalogFromRows(const [
  [
    '{service} is temporarily unavailable',
    '{service} no está disponible temporalmente',
    '{service} está temporariamente indisponível',
    '{service} est temporairement indisponible',
    '{service} अस्थायी रूप से उपलब्ध नहीं है',
    '{service} ist vorübergehend nicht verfügbar',
  ],
  [
    'Cannot reach {service}',
    'No se puede conectar con {service}',
    'Não foi possível conectar a {service}',
    'Impossible de joindre {service}',
    '{service} से कनेक्ट नहीं हो पा रहा है',
    '{service} ist nicht erreichbar',
  ],
  [
    '{service} is responding again',
    '{service} vuelve a responder',
    '{service} voltou a responder',
    '{service} répond à nouveau',
    '{service} फिर से काम कर रहा है',
    '{service} antwortet wieder',
  ],
  [
    'Repeated server errors. Some features may not work. Try again later or use another source.',
    'Errores repetidos del servidor. Algunas funciones podrían no funcionar. Inténtalo más tarde o usa otra fuente.',
    'Erros repetidos no servidor. Alguns recursos podem não funcionar. Tente mais tarde ou use outra fonte.',
    'Erreurs répétées du serveur. Certaines fonctions peuvent être indisponibles. Réessayez plus tard ou utilisez une autre source.',
    'सर्वर पर बार-बार त्रुटियाँ आ रही हैं। कुछ सुविधाएँ काम नहीं कर सकतीं। बाद में कोशिश करें या दूसरा स्रोत चुनें।',
    'Wiederholte Serverfehler. Einige Funktionen sind möglicherweise nicht verfügbar. Versuche es später erneut oder nutze eine andere Quelle.',
  ],
  [
    'Check your internet connection and try again. A service outage has not been confirmed.',
    'Revisa tu conexión a internet e inténtalo de nuevo. No se ha confirmado una caída del servicio.',
    'Verifique sua conexão à internet e tente novamente. Uma falha no serviço não foi confirmada.',
    'Vérifiez votre connexion Internet et réessayez. Une panne du service n’a pas été confirmée.',
    'अपना इंटरनेट कनेक्शन जाँचें और फिर कोशिश करें। सेवा बंद होने की पुष्टि नहीं हुई है।',
    'Prüfe deine Internetverbindung und versuche es erneut. Ein Dienstausfall wurde nicht bestätigt.',
  ],
  [
    'Requests to this service are working again.',
    'Las solicitudes a este servicio vuelven a funcionar.',
    'As solicitações a este serviço voltaram a funcionar.',
    'Les requêtes vers ce service fonctionnent à nouveau.',
    'इस सेवा के अनुरोध फिर से काम कर रहे हैं।',
    'Anfragen an diesen Dienst funktionieren wieder.',
  ],
]);
