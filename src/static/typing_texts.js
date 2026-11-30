// Tipptrainer (/typing): words and sentences for the subjects, for a sixth
// grade (typing_trainer.js takes what the open keys allow). Fixed texts –
// students don't bring their own. Nouns keep their capital (German nouns come
// once capitals are open); no apostrophes (the trainer has no such key).
window.TYPING_TEXTS = {
    de: {
        label: 'Deutsch',
        words: ('lesen schreiben erzählen berichten beschreiben reimen vorlesen fragen sagen spannend lustig traurig ' +
            'kurz lang laut leise schnell langsam groß klein alt neu frech schlau mutig ' +
            'Nomen Verb Adjektiv Artikel Satz Wort Text Buch Seite Gedicht Reim Strophe Vers Märchen Fabel Sage ' +
            'Erzählung Geschichte Brief Bericht Komma Punkt Silbe Buchstabe Umlaut Wortart Zeitform Gegenwart ' +
            'Vergangenheit Zukunft Subjekt Prädikat Objekt Fuchs Rabe Wolf Hexe Riese Zwerg König Prinzessin Turm Schloss').split(' '),
        sentences: [
            'Nomen schreibt man groß.',
            'Verben sagen, was jemand tut.',
            'Der Fuchs ist schlau und frech.',
            'Im Märchen siegt am Ende das Gute.',
            'Eine Fabel hat am Schluss eine Lehre.',
            'Das Gedicht hat drei Strophen.',
            'Am Satzende steht ein Punkt.',
            'Gestern lasen wir eine spannende Geschichte.',
            'Die Prinzessin wohnt in einem hohen Turm.',
            'Der Rabe saß mit einem Käse auf dem Ast.',
            'Der Riese schläft, der Zwerg schleicht leise vorbei.',
            'Adjektive beschreiben, wie etwas ist.',
            'Wer hat den Brief geschrieben?',
            'Lies den Text und beantworte die Fragen!',
            'Im Wald wohnt ein alter Wolf.',
        ],
    },
    gewi: {
        label: 'Gewi',
        words: ('jagen sammeln wandern bauen herrschen wählen leben ' +
            'Steinzeit Jäger Sammler Faustkeil Höhle Feuer Mammut Ägypten Nil Pharao Pyramide Mumie Tempel ' +
            'Griechen Athen Olympia Rom Kaiser Kontinent Europa Afrika Asien Amerika Australien Ozean Karte ' +
            'Kompass Norden Süden Osten Westen Klima Wüste Regenwald Gebirge Fluss Insel Stadt Dorf Berlin ' +
            'Bezirk Rathaus Demokratie Wahl Regel Gesetz').split(' '),
        sentences: [
            'In der Steinzeit lebten die Menschen als Jäger und Sammler.',
            'Mit einem Faustkeil konnte man schneiden und schaben.',
            'Der Nil brachte Ägypten fruchtbaren Schlamm.',
            'Die Pyramiden waren Gräber für die Pharaonen.',
            'In Olympia gab es die ersten Olympischen Spiele.',
            'Der Sage nach wurde Rom von Romulus gegründet.',
            'Die Kompassnadel zeigt nach Norden.',
            'Europa ist ein Kontinent mit vielen Ländern.',
            'Berlin hat zwölf Bezirke, einer davon ist Steglitz-Zehlendorf.',
            'In einer Demokratie wählen die Menschen ihre Vertreter.',
            'Kinder haben das Recht, ihre Meinung zu sagen.',
            'Im Regenwald regnet es fast jeden Tag.',
            'Die Wüste Sahara liegt in Afrika.',
            'Auf einer Karte ist oben meistens Norden.',
        ],
    },
    la: {
        label: 'Latein',
        words: ('amicus amica servus serva dominus domina villa via aqua terra porta puella puer filius filia ' +
            'pater mater frater soror rex regina deus dea forum templum populus homo vir femina equus canis ' +
            'cibus silva insula patria nauta agricola et sed non nunc iam semper saepe hodie cras ubi cur quis ' +
            'quid est sunt esse laborat vocat amat videt audit venit ridet clamat debet sedet stat currit dicit ' +
            'legit scribit salve salvete vale valete bene male magnus parvus bonus laetus multi ' +
            'Marcus Cornelia Quintus Iulia Roma Gaius Lucius Claudia').split(' '),
        sentences: [
            'Salve, Marce!',
            'Servus in villa laborat.',
            'Puella amicam vocat.',
            'Marcus et Cornelia in foro sunt.',
            'Dominus servum videt.',
            'Puellae rident.',
            'Ubi est Quintus?',
            'Equus in via stat.',
            'Nauta in insula est.',
            'Agricola aquam portat.',
            'Filia patrem et matrem audit.',
            'Amici clamant: Vale, Gai!',
            'Roma magna est.',
            'Hodie in templo sumus.',
            'Servi saepe laborant.',
        ],
    },
    en: {
        label: 'Englisch',
        words: ('school teacher friend family mother father sister brother house garden room kitchen table chair ' +
            'window door book pen pencil bag ruler apple banana bread milk water tea dog cat horse bird rabbit ' +
            'red blue green yellow black white big small happy sad old new nice funny play read write sing swim ' +
            'run go come like love have help see look listen sleep eat drink today tomorrow morning evening ' +
            'birthday holiday weather sun rain snow football music game park street city bus train bike ' +
            'Monday Tuesday Wednesday Thursday Friday Saturday Sunday London').split(' '),
        sentences: [
            'My name is Lisa.',
            'I like football and music.',
            'We go to school by bus.',
            'Where is my pencil case?',
            'Today it is sunny and warm.',
            'My brother has got a dog.',
            'Can you help me, please?',
            'The cat is under the table.',
            'On Saturday we visit our grandma.',
            'I am eleven years old.',
            'What time is it?',
            'She reads a book in the garden.',
            'London is a big city.',
            'We have English on Monday.',
            'The birds sing in the morning.',
        ],
    },
};
