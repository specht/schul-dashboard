// Tipptrainer (/typing): words and sentences for the subjects, for a sixth
// grade (typing_trainer.js takes what the open keys allow). Fixed texts –
// students don't bring their own. Nouns keep their capital (German nouns come
// once capitals are open); digits, quotes, brackets and apostrophes only in
// what the last steps allow (typing_trainer.js checks every character).
// The subjects in the order of the trainer's row: Deutsch, Gewi, Englisch, Latein.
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
            'Der Rabe saß mit einem Stück Käse auf dem Ast.',
            'Der Riese schläft, der Zwerg schleicht leise vorbei.',
            'Adjektive beschreiben, wie etwas ist.',
            'Wer hat den Brief geschrieben?',
            'Lies den Text und beantworte die Fragen!',
            'Im Wald wohnt ein alter Wolf.',
            // with digits and the signs of the last steps
            'Lies S. 34, Nr. 5 und unterstreiche alle Nomen.',
            'Der Fuchs sagte: "Die Trauben sind mir zu sauer."',
            'Unser Diktat hat 120 Wörter; morgen schreiben wir es.',
            'Das Gedicht (drei Strophen) lernen wir bis Freitag.',
            'Wir lesen Kapitel 7 bis 9 und schreiben eine Zusammenfassung.',
        ],
        // fluent writing: short connected texts
        paragraphs: [
            'Es war einmal ein kleiner Fuchs, der im Wald wohnte. Jeden Morgen lief er zum Bach und trank. Eines Tages sah er dort einen Raben mit einem Stück Käse. Der Fuchs überlegte, wie er an den Käse kommen könnte.',
            'Eine Fabel ist eine kurze Geschichte. Meistens sprechen darin Tiere wie Menschen. Am Ende steht oft eine Lehre, die man sich merken soll. Bekannte Fabeln stammen von Äsop.',
            'Heute schreiben wir einen Bericht über den Wandertag. Ein Bericht beantwortet die W-Fragen: Wer? Was? Wann? Wo? Wie? Warum? Er wird sachlich und im Präteritum geschrieben.',
            'Nomen schreibt man groß, Verben und Adjektive klein. Am Satzanfang schreibt man immer groß. Nach einem Doppelpunkt schreibt man groß, wenn ein ganzer Satz folgt.',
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
            'Rom wurde der Sage nach 753 v. Chr. gegründet.',
            'Die Cheopspyramide ist etwa 4500 Jahre alt.',
            'Berlin hat rund 3,9 Millionen Einwohner.',
            'Im Jahr 1492 erreichte Kolumbus Amerika.',
            'Der Nil (etwa 6650 km) ist einer der längsten Flüsse der Welt.',
        ],
        paragraphs: [
            'In der Steinzeit lebten die Menschen als Jäger und Sammler. Sie zogen den Tieren hinterher und wohnten in Höhlen oder Zelten. Werkzeuge stellten sie aus Stein, Holz und Knochen her. Erst später wurden sie sesshaft und bauten Häuser.',
            'Das alte Ägypten lag am Nil. Jedes Jahr trat der Fluss über die Ufer und brachte fruchtbaren Schlamm. So konnten die Bauern Getreide anbauen. An der Spitze des Staates stand der Pharao.',
            'Die Erde hat sieben Kontinente. Der größte Kontinent ist Asien, der kleinste Australien. Der größte Ozean ist der Pazifik. Auf einer Karte zeigt die Legende, was die Farben und Zeichen bedeuten.',
            'In einer Demokratie bestimmen die Bürger mit. Sie wählen Vertreter, die für sie Entscheidungen treffen. Auch in der Schule gibt es Wahlen, zum Beispiel für die Klassensprecher.',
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
            'On Saturdays we visit our grandma.',
            'I am eleven years old.',
            'What time is it?',
            'She reads a book in the garden.',
            'London is a big city.',
            'We have English on Mondays.',
            'The birds sing in the morning.',
            "Don't forget your homework!",
            "It's 7 o'clock and the bus is late.",
            'My birthday is on 12 May.',
            'Tom says: "Let\'s play football!"',
            'There are 28 students in our class.',
        ],
        paragraphs: [
            "My name is Emma and I'm eleven years old. I live in Berlin with my parents and my little brother. We have got a cat called Mia. On Saturdays I play football for a club.",
            'School starts at 8 o\'clock. First we have English, then Maths. At break we play in the playground. After school I do my homework and meet my friends.',
            "London is the capital of England. It's a very big city with many old buildings. You can see Big Ben and the Tower of London. Many tourists take a boat trip on the Thames.",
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
            'Marcus clamat: "Salve, amice!"',
            'Quintus duos equos et tres canes habet.',
            'Lectio 5: Servus in foro est.',
            'Roma (urbs magna) in Italia est.',
        ],
        paragraphs: [
            'Marcus et Cornelia in villa sunt. Pater in horto laborat. Mater in atrio sedet et legit. Subito servus intrat et clamat: Venite! Amici adsunt!',
            'Hodie Quintus in forum properat. Ibi multi homines sunt. Mercatores clamant, pueri rident. Quintus amicum videt et salutat: Salve, Gai!',
            'Puella aquam portat. Via longa est, sed puella laeta est. Nam in villa mater et soror exspectant. Tandem puella domum venit.',
        ],
    },
};
