# CineCam installer screens. Dot-sourced by install.ps1.
# ASCII art stays in its own space. Palm trees sit left and right of the logo.

$script:UiLang = "en"
$script:UiVersion = "0.0.0"

$script:UiText = @{
    en = @{
        looking = "Looking for VISE on this PC..."
        found_one = "Found VISE here:"
        found_many = "Found more than one VISE folder. Pick the one you play with:"
        pick_folder = "Type a number, then press Enter."
        drag = "VISE was not found"
        bad_folder = "That folder is not a VISE scripts folder. Try again."
        vise_ok = "VISE is installed."
        vise_missing = "VISE was not found beside that scripts folder. Install VISE 0.9.8 first."
        luau_ok = "Scripts are turned on."
        luau_missing = "Scripts are off. CineCam cannot start until vise-luau.asi is enabled in VISE."
        continue_anyway = "Continue anyway?"
        lang_title = "Which language should CineCam use?"
        input_title = "How do you play?"
        input_pad = "Controller"
        input_mkb = "Mouse and keyboard"
        input_default = "Controller is the default."
        mkb_warn = "CineCam {0} is controller-first, a native console experience. Mouse and keyboard support is incomplete in {0}."
        cars_title = "Turn CineCam on for every car?"
        cars_yes = "Yes, start it when I get in"
        cars_no = "No, I will turn it on with the camera key"
        view_title = "Which camera should CineCam start with?"
        view_note = "Pick the camera CineCam starts with. Choosing one copies the files. You can change the camera later in the menu."
        keep_title = "CineCam is already set up on this PC."
        keep_yes = "Keep my current settings"
        keep_no = "Ask the setup questions again"
        privacy = "CineCam collects no telemetry, hardware info, or IDs. Setup shares the installer answers and the choices you make. Those shares are for analytics and for understanding the community, usage, and player feedback. The data is anonymous and goes only to HungryBamba, the official developer."
        installing = "Installing CineCam..."
        done = "CineCam is installed."
        play = "Start story mode and get in a car. F2 opens the menu. F3 turns the camera on or off."
        share_title = "Share these install answers with the developer?"
        share_help = "This is optional. Nothing else is collected from this PC. The answers help with updates, maintenance, and support."
        share_yes = "Yes, share these answers"
        share_no = "No, keep them here"
        share_sent = "Thank you. The answers were sent."
        share_fail = "The answers could not be sent. CineCam is still installed."
        share_skip = "Nothing was sent."
        share_kept = "setup answers: kept from the last install"
        yes = "Yes"
        no = "No"
        cancelled = "Install cancelled."
        next = "Continue"
        back = "Back"
        close = "Close"
        browse = "Choose folder"
        choose_lang = "Choose a language"
        folder_hint = "Drag the VISE scripts folder into this window, or choose it."
        folder_path = "VISE scripts folder"
        use_folder = "Use this folder"
        drop_zone = "Drop the VISE scripts folder here"
        folder_pick = "Pick the VISE folder you play with."
        folder_other = "Wrong folder? Choose another, or drag the VISE scripts folder into this window."
        browse_other = "Choose another folder"
        lang_help = "This language is used by the installer and by the CineCam menu in the game."
        folder_help = "CineCam installs into the VISE scripts folder. The highlighted folder is the one that will be used."
        keep_help = "Keep installs with the language, controls, start mode, and camera already saved on this PC. Ask again walks through those questions."
        cars_help = "Yes starts CineCam when you get in a car. No waits until you press the camera key. You can change this later in the menu."
        vise_title = "Check this VISE install"
        vise_help = "CineCam needs VISE 0.9.8, and scripts must stay on. You can still copy the files into this folder."
        input_help = "Pick how you drive. Controller is the default. CineCam {0} is built for controller first. Mouse and keyboard support is incomplete."
    }
}

function Add-UiLang([string]$Code, [hashtable]$Map) {
    $script:UiText[$Code] = $Map
}

Add-UiLang "es" @{
    looking = "Buscando VISE en este PC..."
    found_one = "VISE encontrado aqui:"
    found_many = "Hay mas de una carpeta de VISE. Elige la que usas para jugar:"
    pick_folder = "Escribe un numero y pulsa Enter."
    drag = "No se encontro VISE"
    bad_folder = "Esa carpeta no es la carpeta scripts de VISE. Prueba otra vez."
    vise_ok = "VISE esta instalado."
    vise_missing = "No se encontro VISE junto a esa carpeta scripts. Instala VISE 0.9.8 primero."
    luau_ok = "Los scripts estan activados."
    luau_missing = "Los scripts estan apagados. CineCam no arranca hasta activar vise-luau.asi en VISE."
    continue_anyway = "Continuar de todos modos?"
    lang_title = "Que idioma debe usar CineCam?"
    input_title = "Como juegas?"
    input_pad = "Mando"
    input_mkb = "Raton y teclado"
    input_default = "El mando es la opcion predeterminada."
    mkb_warn = "CineCam {0} esta pensado primero para mando, como en consola. El raton y el teclado aun estan incompletos en {0}."
    cars_title = "Activar CineCam en cada coche?"
    cars_yes = "Si, al entrar"
    cars_no = "No, lo activo con la tecla de camara"
    view_title = "Con que camara debe empezar CineCam?"
    view_note = "Elige la camara con la que arranca CineCam. Al elegirla se copian los archivos. Luego puedes cambiarla en el menu."
    keep_title = "CineCam ya esta configurado en este PC."
    keep_yes = "Mantener mis ajustes"
    keep_no = "Volver a hacer las preguntas"
    privacy = "CineCam no recoge telemetria, datos del equipo ni identificadores. La instalacion comparte las respuestas del instalador y las opciones que eliges. Esos datos sirven para analitica y para entender la comunidad, el uso y los comentarios de los jugadores. Los datos son anonimos y van solo a HungryBamba, el desarrollador oficial."
    installing = "Instalando CineCam..."
    done = "CineCam esta instalado."
    play = "Entra en el modo historia y sube a un coche. F2 abre el menu. F3 enciende o apaga la camara."
    share_title = "Compartir estas respuestas con el desarrollador?"
    share_help = "Es opcional. No se recoge nada mas de este PC. Las respuestas ayudan con actualizaciones, mantenimiento y soporte."
    share_yes = "Si, compartir estas respuestas"
    share_no = "No, dejarlas aqui"
    share_sent = "Gracias. Las respuestas se enviaron."
    share_fail = "No se pudieron enviar las respuestas. CineCam sigue instalado."
    share_skip = "No se envio nada."
    share_kept = "respuestas: se mantienen las de la ultima instalacion"
    yes = "Si"
    no = "No"
    cancelled = "Instalacion cancelada."
    next = "Continuar"
    back = "Atras"
    close = "Cerrar"
    browse = "Elegir carpeta"
    choose_lang = "Elige un idioma"
    folder_hint = "Arrastra la carpeta scripts de VISE a esta ventana, o eligela."
    folder_path = "Carpeta scripts de VISE"
    use_folder = "Usar esta carpeta"
    drop_zone = "Suelta aqui la carpeta scripts de VISE"
    folder_pick = "Elige la carpeta de VISE con la que juegas."
    folder_other = "Carpeta incorrecta? Elige otra, o arrastra la carpeta scripts de VISE a esta ventana."
    browse_other = "Elegir otra carpeta"
    lang_help = "Este idioma se usa en el instalador y en el menu de CineCam dentro del juego."
    folder_help = "CineCam se instala en la carpeta scripts de VISE. La carpeta marcada es la que se usara."
    keep_help = "Mantener instala con el idioma, los controles, el arranque y la camara ya guardados en este PC. Volver a preguntar recorre esas preguntas."
    cars_help = "Si enciende CineCam al entrar en un coche. No espera a que pulses la tecla de camara. Luego puedes cambiarlo en el menu."
    vise_title = "Revisa esta instalacion de VISE"
    vise_help = "CineCam necesita VISE 0.9.8 y los scripts activados. Aun puedes copiar los archivos a esta carpeta."
    input_help = "Elige como conduces. El mando es la opcion predeterminada. CineCam {0} esta pensado primero para mando. El raton y el teclado aun estan incompletos."
}

Add-UiLang "fr" @{
    looking = "Recherche de VISE sur ce PC..."
    found_one = "VISE trouve ici :"
    found_many = "Plusieurs dossiers VISE ont ete trouves. Choisissez celui du jeu :"
    pick_folder = "Tapez un numero, puis Entree."
    drag = "VISE est introuvable"
    bad_folder = "Ce dossier n'est pas le dossier scripts de VISE. Reessayez."
    vise_ok = "VISE est installe."
    vise_missing = "VISE est introuvable a cote de ce dossier scripts. Installez VISE 0.9.8 d'abord."
    luau_ok = "Les scripts sont actives."
    luau_missing = "Les scripts sont desactives. CineCam ne demarre pas tant que vise-luau.asi n'est pas active dans VISE."
    continue_anyway = "Continuer quand meme ?"
    lang_title = "Quelle langue CineCam doit-il utiliser ?"
    input_title = "Comment jouez-vous ?"
    input_pad = "Manette"
    input_mkb = "Souris et clavier"
    input_default = "La manette est le choix par defaut."
    mkb_warn = "CineCam {0} est d'abord prevu pour la manette, comme sur console. La souris et le clavier sont incomplets dans {0}."
    cars_title = "Activer CineCam dans chaque voiture ?"
    cars_yes = "Oui, des que je monte"
    cars_no = "Non, je l'active avec la touche camera"
    view_title = "Avec quelle camera CineCam doit-il demarrer ?"
    view_note = "Choisissez la camera de depart de CineCam. Ce choix copie les fichiers. Vous pourrez la changer dans le menu."
    keep_title = "CineCam est deja configure sur ce PC."
    keep_yes = "Garder mes reglages"
    keep_no = "Reposer les questions"
    privacy = "CineCam ne collecte pas de telemetrie, d'infos materielles ni d'identifiants. L'installation partage les reponses de l'installateur et les choix que vous faites. Ces donnees servent a l'analyse et a comprendre la communaute, l'usage et les retours des joueurs. Les donnees sont anonymes et vont seulement a HungryBamba, le developpeur officiel."
    installing = "Installation de CineCam..."
    done = "CineCam est installe."
    play = "Lancez le mode histoire et montez dans une voiture. F2 ouvre le menu. F3 active ou coupe la camera."
    share_title = "Partager ces reponses d'installation avec le developpeur ?"
    share_help = "C'est facultatif. Rien d'autre n'est collecte sur ce PC. Les reponses aident pour les mises a jour, l'entretien et le support."
    share_yes = "Oui, partager ces reponses"
    share_no = "Non, les garder ici"
    share_sent = "Merci. Les reponses ont ete envoyees."
    share_fail = "Les reponses n'ont pas pu etre envoyees. CineCam reste installe."
    share_skip = "Rien n'a ete envoye."
    share_kept = "reponses : celles de la derniere installation sont gardees"
    yes = "Oui"
    no = "Non"
    cancelled = "Installation annulee."
    next = "Continuer"
    back = "Retour"
    close = "Fermer"
    browse = "Choisir le dossier"
    choose_lang = "Choisissez une langue"
    folder_hint = "Glissez le dossier scripts de VISE dans cette fenetre, ou choisissez-le."
    folder_path = "Dossier scripts de VISE"
    use_folder = "Utiliser ce dossier"
    drop_zone = "Deposez le dossier scripts de VISE ici"
    folder_pick = "Choisissez le dossier VISE du jeu."
    folder_other = "Mauvais dossier ? Choisissez-en un autre, ou glissez le dossier scripts de VISE dans cette fenetre."
    browse_other = "Choisir un autre dossier"
    lang_help = "Cette langue sert a l'installateur et au menu CineCam dans le jeu."
    folder_help = "CineCam s'installe dans le dossier scripts de VISE. Le dossier surligne est celui qui sera utilise."
    keep_help = "Garder installe avec la langue, les commandes, le demarrage et la camera deja enregistres sur ce PC. Reposer les questions parcourt ces choix a nouveau."
    cars_help = "Oui active CineCam quand vous montez dans une voiture. Non attend la touche camera. Vous pourrez le changer dans le menu."
    vise_title = "Verifier cette installation de VISE"
    vise_help = "CineCam a besoin de VISE 0.9.8 et des scripts actives. Vous pouvez quand meme copier les fichiers dans ce dossier."
    input_help = "Choisissez comment vous conduisez. La manette est le choix par defaut. CineCam {0} est d'abord prevu pour la manette. La souris et le clavier sont incomplets."
}

Add-UiLang "de" @{
    looking = "Suche VISE auf diesem PC..."
    found_one = "VISE gefunden:"
    found_many = "Mehr als ein VISE-Ordner gefunden. Waehle den, mit dem du spielst:"
    pick_folder = "Nummer eingeben und Enter druecken."
    drag = "VISE wurde nicht gefunden"
    bad_folder = "Das ist kein VISE-Ordner scripts. Nochmal versuchen."
    vise_ok = "VISE ist installiert."
    vise_missing = "Neben diesem scripts-Ordner wurde kein VISE gefunden. Installiere zuerst VISE 0.9.8."
    luau_ok = "Skripte sind eingeschaltet."
    luau_missing = "Skripte sind aus. CineCam startet erst, wenn vise-luau.asi in VISE an ist."
    continue_anyway = "Trotzdem fortfahren?"
    lang_title = "Welche Sprache soll CineCam nutzen?"
    input_title = "Womit spielst du?"
    input_pad = "Controller"
    input_mkb = "Maus und Tastatur"
    input_default = "Controller ist die Vorgabe."
    mkb_warn = "CineCam {0} ist zuerst fuer Controller gedacht, wie auf der Konsole. Maus und Tastatur sind in {0} noch unvollstaendig."
    cars_title = "CineCam in jedem Auto einschalten?"
    cars_yes = "Ja, beim Einsteigen"
    cars_no = "Nein, ich schalte es mit der Kamerataste ein"
    view_title = "Mit welcher Kamera soll CineCam starten?"
    view_note = "Waehle die Kamera, mit der CineCam startet. Die Wahl kopiert die Dateien. Spaeter kannst du sie im Menue aendern."
    keep_title = "CineCam ist auf diesem PC schon eingerichtet."
    keep_yes = "Meine Einstellungen behalten"
    keep_no = "Die Fragen noch einmal stellen"
    privacy = "CineCam sammelt keine Telemetrie, keine Hardwareinfos und keine IDs. Die Installation teilt die Installationsantworten und die Entscheidungen, die du triffst. Diese Daten helfen bei der Auswertung und dabei, die Community, die Nutzung und das Feedback der Spieler zu verstehen. Die Daten sind anonym und gehen nur an HungryBamba, den offiziellen Entwickler."
    installing = "CineCam wird installiert..."
    done = "CineCam ist installiert."
    play = "Starte den Story-Modus und steig in ein Auto. F2 oeffnet das Menue. F3 schaltet die Kamera ein oder aus."
    share_title = "Diese Installationsantworten mit dem Entwickler teilen?"
    share_help = "Das ist freiwillig. Sonst wird nichts von diesem PC gesammelt. Die Antworten helfen bei Updates, Pflege und Support."
    share_yes = "Ja, diese Antworten teilen"
    share_no = "Nein, hier behalten"
    share_sent = "Danke. Die Antworten wurden gesendet."
    share_fail = "Die Antworten konnten nicht gesendet werden. CineCam bleibt installiert."
    share_skip = "Es wurde nichts gesendet."
    share_kept = "Antworten der letzten Installation bleiben"
    yes = "Ja"
    no = "Nein"
    cancelled = "Installation abgebrochen."
    next = "Weiter"
    back = "Zurueck"
    close = "Schliessen"
    browse = "Ordner waehlen"
    choose_lang = "Sprache waehlen"
    folder_hint = "Ziehe den VISE-Ordner scripts in dieses Fenster, oder waehle ihn."
    folder_path = "VISE-Ordner scripts"
    use_folder = "Diesen Ordner verwenden"
    drop_zone = "Lege den VISE-Ordner scripts hier ab"
    folder_pick = "Waehle den VISE-Ordner, mit dem du spielst."
    folder_other = "Falscher Ordner? Waehle einen anderen, oder ziehe den VISE-Ordner scripts in dieses Fenster."
    browse_other = "Anderen Ordner waehlen"
    lang_help = "Diese Sprache gilt fuer das Installationsprogramm und das CineCam-Menue im Spiel."
    folder_help = "CineCam wird in den VISE-Ordner scripts installiert. Der markierte Ordner wird verwendet."
    keep_help = "Behalten installiert mit Sprache, Steuerung, Start und Kamera, die auf diesem PC schon gespeichert sind. Nochmal fragen stellt diese Fragen erneut."
    cars_help = "Ja schaltet CineCam ein, wenn du in ein Auto steigst. Nein wartet auf die Kamerataste. Spaeter kannst du das im Menue aendern."
    vise_title = "Diese VISE-Installation pruefen"
    vise_help = "CineCam braucht VISE 0.9.8 und eingeschaltete Skripte. Du kannst die Dateien trotzdem in diesen Ordner kopieren."
    input_help = "Waehle, womit du faehrst. Controller ist die Vorgabe. CineCam {0} ist zuerst fuer Controller gedacht. Maus und Tastatur sind noch unvollstaendig."
}

Add-UiLang "pt" @{
    looking = "A procurar o VISE neste PC..."
    found_one = "VISE encontrado aqui:"
    found_many = "Foi encontrada mais de uma pasta do VISE. Escolha a que usa para jogar:"
    pick_folder = "Escreva um numero e prima Enter."
    drag = "O VISE nao foi encontrado"
    bad_folder = "Essa pasta nao e a pasta scripts do VISE. Tente outra vez."
    vise_ok = "O VISE esta instalado."
    vise_missing = "O VISE nao foi encontrado ao lado dessa pasta scripts. Instale o VISE 0.9.8 primeiro."
    luau_ok = "Os scripts estao ligados."
    luau_missing = "Os scripts estao desligados. O CineCam nao arranca enquanto vise-luau.asi nao estiver ativo no VISE."
    continue_anyway = "Continuar mesmo assim?"
    lang_title = "Que idioma deve o CineCam usar?"
    input_title = "Como joga?"
    input_pad = "Comando"
    input_mkb = "Rato e teclado"
    input_default = "O comando e a opcao predefinida."
    mkb_warn = "O CineCam {0} foi feito primeiro para comando, como na consola. O rato e o teclado ainda estao incompletos em {0}."
    cars_title = "Ligar o CineCam em todos os carros?"
    cars_yes = "Sim, quando entro"
    cars_no = "Nao, eu ligo com a tecla da camera"
    view_title = "Com que camera deve o CineCam comecar?"
    view_note = "Escolha a camera com que o CineCam comeca. A escolha copia os ficheiros. Depois pode muda-la no menu."
    keep_title = "O CineCam ja esta configurado neste PC."
    keep_yes = "Manter as minhas definicoes"
    keep_no = "Fazer as perguntas outra vez"
    privacy = "O CineCam nao recolhe telemetria, dados de hardware nem IDs. A instalacao partilha as respostas do instalador e as escolhas que faz. Esses dados servem para analise e para entender a comunidade, o uso e o feedback dos jogadores. Os dados sao anonimos e vao so para o HungryBamba, o programador oficial."
    installing = "A instalar o CineCam..."
    done = "O CineCam esta instalado."
    play = "Entre no modo historia e entre num carro. F2 abre o menu. F3 liga ou desliga a camera."
    share_title = "Partilhar estas respostas com o programador?"
    share_help = "E opcional. Nada mais e recolhido deste PC. As respostas ajudam em atualizacoes, manutencao e suporte."
    share_yes = "Sim, partilhar estas respostas"
    share_no = "Nao, ficar com elas aqui"
    share_sent = "Obrigado. As respostas foram enviadas."
    share_fail = "Nao foi possivel enviar as respostas. O CineCam continua instalado."
    share_skip = "Nada foi enviado."
    share_kept = "respostas: ficam as da ultima instalacao"
    yes = "Sim"
    no = "Nao"
    cancelled = "Instalacao cancelada."
    next = "Continuar"
    back = "Voltar"
    close = "Fechar"
    browse = "Escolher pasta"
    choose_lang = "Escolha um idioma"
    folder_hint = "Arraste a pasta scripts do VISE para esta janela, ou escolha-a."
    folder_path = "Pasta scripts do VISE"
    use_folder = "Usar esta pasta"
    drop_zone = "Solte aqui a pasta scripts do VISE"
    folder_pick = "Escolha a pasta do VISE com que joga."
    folder_other = "Pasta errada? Escolha outra, ou arraste a pasta scripts do VISE para esta janela."
    browse_other = "Escolher outra pasta"
    lang_help = "Este idioma e usado no instalador e no menu do CineCam dentro do jogo."
    folder_help = "O CineCam instala-se na pasta scripts do VISE. A pasta marcada e a que sera usada."
    keep_help = "Manter instala com o idioma, os comandos, o arranque e a camera ja guardados neste PC. Perguntar de novo volta a fazer essas perguntas."
    cars_help = "Sim liga o CineCam quando entra num carro. Nao espera pela tecla da camera. Depois pode mudar isto no menu."
    vise_title = "Verificar esta instalacao do VISE"
    vise_help = "O CineCam precisa do VISE 0.9.8 e dos scripts ligados. Ainda pode copiar os ficheiros para esta pasta."
    input_help = "Escolha como conduz. O comando e a opcao predefinida. O CineCam {0} foi feito primeiro para comando. O rato e o teclado ainda estao incompletos."
}

Add-UiLang "ru" @{
    looking = "Ищу VISE на этом ПК..."
    found_one = "VISE найден здесь:"
    found_many = "Найдено больше одной папки VISE. Выберите ту, с которой играете:"
    pick_folder = "Введите номер и нажмите Enter."
    drag = "VISE не найден"
    bad_folder = "Это не папка scripts от VISE. Попробуйте ещё раз."
    vise_ok = "VISE установлен."
    vise_missing = "Рядом с этой папкой scripts нет VISE. Сначала установите VISE 0.9.8."
    luau_ok = "Скрипты включены."
    luau_missing = "Скрипты выключены. CineCam не запустится, пока в VISE не включён vise-luau.asi."
    continue_anyway = "Всё равно продолжить?"
    lang_title = "Какой язык должен использовать CineCam?"
    input_title = "Как вы играете?"
    input_pad = "Геймпад"
    input_mkb = "Мышь и клавиатура"
    input_default = "По умолчанию выбран геймпад."
    mkb_warn = "CineCam {0} рассчитан сначала на геймпад, как на консоли. Мышь и клавиатура в {0} ещё неполные."
    cars_title = "Включать CineCam в каждой машине?"
    cars_yes = "Да, когда я сажусь"
    cars_no = "Нет, я включу клавишей камеры"
    view_title = "С какой камеры должен стартовать CineCam?"
    view_note = "Выберите камеру, с которой стартует CineCam. Выбор копирует файлы. Потом её можно сменить в меню."
    keep_title = "CineCam на этом ПК уже настроен."
    keep_yes = "Оставить мои настройки"
    keep_no = "Задать вопросы снова"
    privacy = "CineCam не собирает телеметрию, сведения о железе и идентификаторы. Установка отправляет ответы установщика и выбранные вами варианты. Эти данные нужны для аналитики и для понимания сообщества, использования и отзывов игроков. Данные анонимны и уходят только HungryBamba, официальному разработчику."
    installing = "Устанавливаю CineCam..."
    done = "CineCam установлен."
    play = "Запустите режим истории и сядьте в машину. F2 открывает меню. F3 включает и выключает камеру."
    share_title = "Отправить эти ответы установки разработчику?"
    share_help = "Это по желанию. Больше ничего с этого ПК не собирается. Ответы помогают с обновлениями, поддержкой и сопровождением."
    share_yes = "Да, отправить эти ответы"
    share_no = "Нет, оставить их здесь"
    share_sent = "Спасибо. Ответы отправлены."
    share_fail = "Ответы не удалось отправить. CineCam всё равно установлен."
    share_skip = "Ничего не отправлено."
    share_kept = "ответы прошлой установки остаются"
    yes = "Да"
    no = "Нет"
    cancelled = "Установка отменена."
    next = "Далее"
    back = "Назад"
    close = "Закрыть"
    browse = "Выбрать папку"
    choose_lang = "Выберите язык"
    folder_hint = "Перетащите папку scripts из VISE в это окно или выберите её."
    folder_path = "Папка scripts от VISE"
    use_folder = "Использовать эту папку"
    drop_zone = "Перетащите сюда папку scripts из VISE"
    folder_pick = "Выберите папку VISE, с которой играете."
    folder_other = "Не та папка? Выберите другую или перетащите папку scripts из VISE в это окно."
    browse_other = "Выбрать другую папку"
    lang_help = "Этот язык используется установщиком и меню CineCam в игре."
    folder_help = "CineCam ставится в папку scripts от VISE. Будет использована выделенная папка."
    keep_help = "Оставить ставит CineCam с языком, управлением, запуском и камерой, уже записанными на этом ПК. Задать вопросы снова проходит эти вопросы заново."
    cars_help = "Да включает CineCam, когда вы садитесь в машину. Нет ждёт клавишу камеры. Потом это можно сменить в меню."
    vise_title = "Проверьте эту установку VISE"
    vise_help = "CineCam нужен VISE 0.9.8 и включённые скрипты. Файлы всё равно можно скопировать в эту папку."
    input_help = "Выберите, как вы ведёте машину. По умолчанию выбран геймпад. CineCam {0} рассчитан сначала на геймпад. Мышь и клавиатура ещё неполные."
}

Add-UiLang "uk" @{
    looking = "Шукаю VISE на цьому ПК..."
    found_one = "VISE знайдено тут:"
    found_many = "Знайдено більше однієї теки VISE. Виберіть ту, з якою граєте:"
    pick_folder = "Введіть номер і натисніть Enter."
    drag = "VISE не знайдено"
    bad_folder = "Це не тека scripts від VISE. Спробуйте ще раз."
    vise_ok = "VISE встановлено."
    vise_missing = "Поруч із цією текою scripts немає VISE. Спочатку встановіть VISE 0.9.8."
    luau_ok = "Скрипти увімкнено."
    luau_missing = "Скрипти вимкнено. CineCam не запуститься, доки в VISE не увімкнено vise-luau.asi."
    continue_anyway = "Все одно продовжити?"
    lang_title = "Яку мову має використовувати CineCam?"
    input_title = "Як ви граєте?"
    input_pad = "Геймпад"
    input_mkb = "Миша і клавіатура"
    input_default = "За замовчуванням вибрано геймпад."
    mkb_warn = "CineCam {0} розрахований спочатку на геймпад, як на консолі. Миша і клавіатура в {0} ще неповні."
    cars_title = "Вмикати CineCam у кожній машині?"
    cars_yes = "Так, коли я сідаю"
    cars_no = "Ні, я увімкну клавішею камери"
    view_title = "З якої камери має стартувати CineCam?"
    view_note = "Виберіть камеру, з якої стартує CineCam. Вибір копіює файли. Потім її можна змінити в меню."
    keep_title = "CineCam на цьому ПК уже налаштовано."
    keep_yes = "Залишити мої налаштування"
    keep_no = "Поставити питання знову"
    privacy = "CineCam не збирає телеметрію, відомості про залізо та ідентифікатори. Встановлення надсилає відповіді інсталятора і вибрані вами варіанти. Ці дані потрібні для аналітики і для розуміння спільноти, використання та відгуків гравців. Дані анонімні і йдуть лише HungryBamba, офіційному розробнику."
    installing = "Встановлюю CineCam..."
    done = "CineCam встановлено."
    play = "Запустіть режим історії і сядьте в машину. F2 відкриває меню. F3 вмикає і вимикає камеру."
    share_title = "Надіслати ці відповіді встановлення розробнику?"
    share_help = "Це за бажанням. Більше нічого з цього ПК не збирається. Відповіді допомагають з оновленнями, підтримкою і супроводом."
    share_yes = "Так, надіслати ці відповіді"
    share_no = "Ні, залишити їх тут"
    share_sent = "Дякуємо. Відповіді надіслано."
    share_fail = "Відповіді не вдалося надіслати. CineCam усе одно встановлено."
    share_skip = "Нічого не надіслано."
    share_kept = "відповіді минулого встановлення лишаються"
    yes = "Так"
    no = "Ні"
    cancelled = "Встановлення скасовано."
    next = "Далі"
    back = "Назад"
    close = "Закрити"
    browse = "Вибрати теку"
    choose_lang = "Виберіть мову"
    folder_hint = "Перетягніть теку scripts з VISE у це вікно або виберіть її."
    folder_path = "Тека scripts від VISE"
    use_folder = "Використати цю теку"
    drop_zone = "Перетягніть сюди теку scripts з VISE"
    folder_pick = "Виберіть теку VISE, з якою граєте."
    folder_other = "Не та тека? Виберіть іншу або перетягніть теку scripts з VISE у це вікно."
    browse_other = "Вибрати іншу теку"
    lang_help = "Ця мова використовується інсталятором і меню CineCam у грі."
    folder_help = "CineCam встановлюється в теку scripts від VISE. Буде використано виділену теку."
    keep_help = "Залишити встановлює CineCam з мовою, керуванням, запуском і камерою, уже записаними на цьому ПК. Поставити питання знову проходить ці питання знову."
    cars_help = "Так вмикає CineCam, коли ви сідаєте в машину. Ні чекає на клавішу камери. Потім це можна змінити в меню."
    vise_title = "Перевірте це встановлення VISE"
    vise_help = "CineCam потребує VISE 0.9.8 і увімкнені скрипти. Файли все одно можна скопіювати в цю теку."
    input_help = "Виберіть, як ви керуєте. За замовчуванням вибрано геймпад. CineCam {0} розрахований спочатку на геймпад. Миша і клавіатура ще неповні."
}

function T([string]$Key) {
    $table = $script:UiText[$script:UiLang]
    if ($null -eq $table -or -not $table.ContainsKey($Key)) {
        $table = $script:UiText["en"]
    }
    return [string]$table[$Key]
}

function Get-CineCamVersion([string]$Root) {
    $entry = Join-Path $Root "src\scripts\cinecam.luau"
    if (Test-Path -LiteralPath $entry) {
        $hit = Select-String -LiteralPath $entry -Pattern 'local VERSION = "([^"]+)"' | Select-Object -First 1
        if ($hit) { return $hit.Matches[0].Groups[1].Value }
    }
    return "0.0.0"
}

function Write-Ui([string]$Text, [ConsoleColor]$Color = [ConsoleColor]::Gray) {
    $old = [Console]::ForegroundColor
    [Console]::ForegroundColor = $Color
    Write-Host $Text
    [Console]::ForegroundColor = $old
}

function Get-Palm([int]$Frame, [string]$Side) {
    $lean = @("  ", " ", "  ", "   ")[$Frame % 4]
    if ($Side -eq "left") {
        return @(
            "$lean\|\|/",
            "$lean \|/ ",
            "$lean  |  ",
            "$lean  |  ",
            "$lean / \ ",
            "$lean/   \"
        )
    }
    return @(
        "\|\|/$lean",
        " \|/ $lean",
        "  |  $lean",
        "  |  $lean",
        " / \ $lean",
        "/   \$lean"
    )
}

function Get-LogoLines {
    return @(
        '   _________ __         _________    __  ___ ',
        '  / ____/  _/ /___  ___/ ____/   |  /  |/  / ',
        ' / /    / // __ \ \/ / /   / /| | / /|_/ /  ',
        '/ /____/ // / / />  / /___/ ___ |/ /  / /   ',
        '\____/___/_/ /_/_/\_\\____/_/  |_/_/  /_/    '
    )
}

function Show-Splash([switch]$Animate) {
    $frames = 1
    if ($Animate) { $frames = 8 }
    for ($i = 0; $i -lt $frames; $i++) {
        if ($Animate -or $i -eq 0) {
            try { Clear-Host } catch { }
        }
        $left = Get-Palm $i "left"
        $right = Get-Palm $i "right"
        $logo = Get-LogoLines
        Write-Host ""
        for ($row = 0; $row -lt 6; $row++) {
            $logoLine = if ($row -gt 0 -and ($row - 1) -lt $logo.Count) { $logo[$row - 1] } else { " " * 44 }
            Write-Host -NoNewline ("  " + $left[$row] + "   ") -ForegroundColor Green
            if ($row -le 2) {
                Write-Host -NoNewline $logoLine -ForegroundColor Magenta
            } else {
                Write-Host -NoNewline $logoLine -ForegroundColor White
            }
            Write-Host ("   " + $right[$row]) -ForegroundColor Green
        }
        Write-Host ""
        Write-Ui ("        CineCam " + $script:UiVersion + "   story mode driving camera") Magenta
        Write-Host ""
        if ($Animate -and $i -lt ($frames - 1)) {
            Start-Sleep -Milliseconds 90
        }
    }
}

function Read-Choice([string]$Prompt, [int]$Min, [int]$Max, [int]$Default) {
    while ($true) {
        Write-Ui $Prompt Yellow
        $raw = Read-Host
        if ([string]::IsNullOrWhiteSpace($raw)) { return $Default }
        $n = 0
        if ([int]::TryParse($raw.Trim(), [ref]$n) -and $n -ge $Min -and $n -le $Max) {
            return $n
        }
    }
}

function Ask-YesNo([string]$Title, [string]$YesLabel, [string]$NoLabel, [int]$Default) {
    Write-Host ""
    Write-Ui $Title Cyan
    Write-Host ("  1  " + $YesLabel)
    Write-Host ("  2  " + $NoLabel)
    $pick = Read-Choice (T "pick_folder") 1 2 $Default
    return ($pick -eq 1)
}
