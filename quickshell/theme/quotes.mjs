// theme/quotes.mjs — separated quote & status action pools, dynamic splash pools, formatters & cover URL helper

// actual attributed quotes by real people, authors, shows, and pioneers.
export const QUOTES = Object.freeze({
    "network_on": [
        "\"no matter where you go, everyone's connected.\" — lain",
        "\"the network is the computer.\" — john gage",
        "\"there is no cloud, it's just someone else's computer.\"",
        "\"information is not knowledge.\" — frank zappa",
        "\"the internet is not a luxury, it's a necessity.\" — barack obama",
        "\"we are all now connected by the internet, like neurons in a giant brain.\" — stephen hawking",
        "\"the internet is the first thing that humanity has built that humanity doesn't understand.\" — eric schmidt",
        "\"any sufficiently advanced technology is indistinguishable from magic.\" — arthur c. clarke",
        "\"the net interprets censorship as damage and routes around it.\" — john gilmore",
        "\"the medium is the message.\" — marshall mcluhan",
        "\"on the internet, nobody knows you're a dog.\" — peter steiner",
        "\"we shape our tools and thereafter our tools shape us.\" — john culkin"
    ],
    "network_off": [
        "\"solitude is fine, but you need someone to tell you that solitude is fine.\" — jean-louis guez de balzac",
        "\"the monotony and solitude of a quiet life stimulates the creative mind.\" — albert einstein",
        "\"no man is an island, entire of itself.\" — john donne",
        "\"hell is other people.\" — jean-paul sartre",
        "\"disconnect to reconnect.\"",
        "\"all of humanity's problems stem from man's inability to sit quietly in a room alone.\" — blaise pascal",
        "\"i never found the companion that was so companionable as solitude.\" — henry david thoreau",
        "\"whosoever is delighted in solitude is either a wild beast or a god.\" — francis bacon",
        "\"in solitude, where we are least alone.\" — lord byron",
        "\"a man can be himself only so long as he is alone.\" — arthur schopenhauer",
        "\"loneliness is the poverty of self; solitude is the richness of self.\" — may sarton"
    ],
    "battery_charging": [
        "\"energy is eternal delight.\" — william blake",
        "\"now i am become death, the destroyer of worlds.\" — bhagavad gita (quoted by j. robert oppenheimer)",
        "\"everything is energy and that's all there is to it.\" — darryl anka",
        "\"patience is bitter, but its fruit is sweet.\" — jean-jacques rousseau",
        "\"energy rightly applied and directed will accomplish anything.\" — nellie bly",
        "\"if you want to find the secrets of the universe, think in terms of energy, frequency and vibration.\" — ralph bergstresser (attributed to nikola tesla)",
        "\"electric power is everywhere present in unlimited quantities.\" — nikola tesla",
        "\"he that can have patience can have what he will.\" — benjamin franklin",
        "\"adopt the pace of nature: her secret is patience.\" — ralph waldo emerson",
        "\"great works are performed not by strength, but by perseverance.\" — samuel johnson"
    ],
    "battery_low": [
        "\"don't panic.\" — douglas adams",
        "\"if you are going through hell, keep going.\"",
        "\"i love deadlines. i like the whooshing sound they make as they fly by.\" — douglas adams",
        "\"time is an illusion. lunchtime doubly so.\" — douglas adams",
        "\"everything ends, and it's always sad. but everything begins again, too.\" — steven moffat (doctor who)",
        "\"how we spend our days is, of course, how we spend our lives.\" — annie dillard",
        "\"the two most powerful warriors are patience and time.\" — leo tolstoy",
        "\"my candle burns at both ends; it will not last the night.\" — edna st. vincent millay",
        "\"all we have to decide is what to do with the time that is given us.\" — j. r. r. tolkien",
        "\"nothing gold can stay.\" — robert frost",
        "\"lost time is never found again.\" — benjamin franklin"
    ],
    "battery_full": [
        "\"chance favors the prepared mind.\" — louis pasteur",
        "\"ready when you are, c.b.!\" — hollywood folklore",
        "\"to infinity and beyond.\" — buzz lightyear",
        "\"the best way out is always through.\" — robert frost",
        "\"before anything else, preparation is the key to success.\"",
        "\"he who has a why to live can bear almost any how.\" — friedrich nietzsche",
        "\"the readiness is all.\" — william shakespeare",
        "\"fortune favors the bold.\" — virgil",
        "\"all right, mr. demille, i'm ready for my close-up.\" — norma desmond (sunset boulevard)",
        "\"begin at the beginning, and go on till you come to the end: then stop.\" — lewis carroll"
    ],
    "media_playing": [
        "\"music is the shorthand of emotion.\" — leo tolstoy",
        "\"without music, life would be a mistake.\" — friedrich nietzsche",
        "\"where words fail, music speaks.\" — hans christian andersen",
        "\"music expresses that which cannot be said and on which it is impossible to be silent.\" — victor hugo",
        "\"one good thing about music, when it hits you, you feel no pain.\" — bob marley",
        "\"after silence, that which comes nearest to expressing the inexpressible is music.\" — aldous huxley",
        "\"music washes away from the soul the dust of everyday life.\" — berthold auerbach",
        "\"if music be the food of love, play on.\" — william shakespeare",
        "\"music is the universal language of mankind.\" — henry wadsworth longfellow",
        "\"music can name the unnameable and communicate the unknowable.\" — leonard bernstein",
        "\"music is enough for a lifetime, but a lifetime is not enough for music.\" — sergei rachmaninoff",
        "\"music should strike fire from the heart of man.\" — ludwig van beethoven"
    ],
    "media_quiet": [
        "\"silence is a source of great strength.\"",
        "\"music is the space between the notes.\"",
        "\"the quieter you become, the more you are able to hear.\" — ram dass",
        "\"silence is sometimes the best answer.\"",
        "\"in silence there is eloquence.\" — rumi",
        "\"he who does not understand your silence will probably not understand your words.\" — elbert hubbard",
        "\"silence is the sleep that nourishes wisdom.\" — francis bacon",
        "\"the notes i handle no better than many pianists. but the pauses between the notes—ah, that is where the art resides.\" — artur schnabel",
        "\"go placidly amid the noise and the haste, and remember what peace there may be in silence.\" — max ehrmann",
        "\"silence is the element in which great things fashion themselves together.\" — thomas carlyle",
        "\"the rest is silence.\" — william shakespeare"
    ],
    "notes_empty": [
        "\"simplicity is prerequisite for reliability.\" — edsger dijkstra",
        "\"perfection is achieved, not when there is nothing more to add, but when there is nothing left to take away.\" — antoine de saint-exupéry",
        "\"the blank page is god's way of letting you know how hard it is to be god.\" — craig vetter",
        "\"brevity is the soul of wit.\" — william shakespeare",
        "\"the secret of getting ahead is getting started.\"",
        "\"to attain knowledge, add things every day. to attain wisdom, remove things every day.\" — lao tzu",
        "\"order and simplification are the first steps toward the mastery of a subject.\" — thomas mann",
        "\"i have made this letter longer than usual because i have not had time to make it shorter.\" — blaise pascal",
        "\"vigorous writing is concise.\" — william strunk jr.",
        "\"the palest ink is better than the best memory.\" — chinese proverb",
        "\"less is more.\" — robert browning"
    ],
    "notifs_empty": [
        "\"no news is good news.\" — italian proverb (via james howell)",
        "\"peace comes from within. do not seek it without.\"",
        "\"silence isn't empty, it's full of answers.\"",
        "\"the art of being wise is the art of knowing what to overlook.\" — william james",
        "\"you have power over your mind—not outside events. realize this, and you will find strength.\" — marcus aurelius",
        "\"stillness is where creativity and solutions to problems are found.\" — eckhart tolle",
        "\"very little is needed to make a happy life; it is all within yourself, in your way of thinking.\" — marcus aurelius",
        "\"nothing can bring you peace but yourself.\" — ralph waldo emerson",
        "\"happiness depends upon ourselves.\" — aristotle",
        "\"wealth consists not in having great possessions, but in having few wants.\" — epictetus",
        "\"a quiet conscience makes one strong.\" — anne frank"
    ],
    "dnd_on": [
        "\"leave me alone, i know what i'm doing.\" — kimi räikkönen",
        "\"i think, therefore i am not answering slack.\" — rené descartes (probably)",
        "\"beware the fury of a patient man.\" — john dryden",
        "\"do not disturb my circles!\" — archimedes",
        "\"hell is other people's notifications.\" — jean-paul sartre (adapted)",
        "\"hell is empty and all the devils are here.\" — william shakespeare",
        "\"the ability to simplify means to eliminate the unnecessary so that the necessary may speak.\" — hans hofmann",
        "\"i want to be alone.\" — greta garbo (grand hotel)",
        "\"focus is a matter of deciding what things you're not going to do.\" — john carmack",
        "\"to be everywhere is to be nowhere.\" — seneca",
        "\"starve your distractions, feed your focus.\""
    ],
    "volume_muted": [
        "\"better to remain silent and be thought a fool than to speak and remove all doubt.\" — maurice switzer",
        "\"speech is silver, silence is golden.\" — traditional proverb (via thomas carlyle)",
        "\"those who know do not speak. those who speak do not know.\" — lao tzu",
        "\"silence is a fence around wisdom.\" — rabbi akiva (pirkei avot)",
        "\"well-timed silence hath more eloquence than speech.\" — martin farquhar tupper",
        "\"wise men speak because they have something to say; fools because they have to say something.\"",
        "\"speech is of time, silence is of eternity.\" — thomas carlyle",
        "\"the empty vessel makes the greatest sound.\" — william shakespeare",
        "\"whereof one cannot speak, thereof one must be silent.\" — ludwig wittgenstein",
        "\"i have often regretted my speech, never my silence.\" — xenocrates"
    ],
    "volume_high": [
        "\"these go to eleven.\" — nigel tufnel (this is spinal tap)",
        "\"too much of a good thing can be wonderful.\" — mae west",
        "\"speak softly and carry a big subwoofer.\" — theodore roosevelt (adapted)",
        "\"louder than god's revolver and twice as shiny.\" — my chemical romance",
        "\"music is the strongest form of magic.\" — marilyn manson",
        "\"one ought, every day at least, to hear a little song.\" — johann wolfgang von goethe",
        "\"music is the best.\" — frank zappa",
        "\"play it fucking loud!\" — bob dylan",
        "\"there is no such thing as an empty space or an empty time. there is always something to see, something to hear.\" — john cage",
        "\"if it's too loud, you're too old.\""
    ],
    "brightness_high": [
        "\"let there be light.\" — genesis 1:3",
        "\"stare not into the sun, lest the sun stare back.\" — friedrich nietzsche (adapted)",
        "\"give light and people will find the way.\" — ella baker",
        "\"it is a strange desire to seek light at 3 am.\"",
        "\"there are two ways of spreading light: to be the candle or the mirror that reflects it.\" — edith wharton",
        "\"nothing can dim the light which shines from within.\" — maya angelou",
        "\"sunlight is said to be the best of disinfectants.\" — louis brandeis",
        "\"more light!\" — johann wolfgang von goethe",
        "\"it is better to light a single candle than to curse the darkness.\" — william l. watkinson",
        "\"light thinks it travels faster than anything, but it is wrong. no matter how fast light travels, it finds the darkness has always got there first.\" — terry pratchett"
    ],
    "brightness_low": [
        "\"there is a crack in everything, that's how the light gets in.\" — leonard cohen",
        "\"night is purer than day; it is better for thinking.\" — elie wiesel",
        "\"listen to them, the children of the night. what music they make!\" — bram stoker (dracula)",
        "\"even the darkest night will end and the sun will rise.\" — victor hugo",
        "\"darkness cannot drive out darkness; only light can do that.\" — martin luther king jr.",
        "\"the stars are not afraid to appear like fireflies.\" — rabindranath tagore",
        "\"only in the darkness can you see the stars.\" — martin luther king jr.",
        "\"the night is dark and full of terrors.\" — george r. r. martin",
        "\"i have loved the stars too fondly to be fearful of the night.\" — sarah williams",
        "\"good things of day begin to droop and drowse.\" — william shakespeare"
    ],
    "idle_inhibited": [
        "\"i'll sleep when i'm dead.\" — warren zevon",
        "\"do not go gentle into that good night.\" — dylan thomas",
        "\"perseverance is not a long race; it is many short races one after the other.\" — walter elliot",
        "\"sleep is for the weak.\" — every programmer ever",
        "\"the woods are lovely, dark and deep, but i have promises to keep, and miles to go before i sleep.\" — robert frost",
        "\"never give in, never, never, never.\" — winston churchill",
        "\"eternal vigilance is the price of liberty.\" — wendell phillips",
        "\"i never sleep, 'cause sleep is the cousin of death.\" — nas",
        "\"stay hungry. stay foolish.\" — stewart brand",
        "\"i am not afraid of storms, for i am learning how to sail my ship.\" — louisa may alcott"
    ],
    "idle_normal": [
        "\"rest when you're weary. refresh and renew yourself.\" — ralph marston",
        "\"sometimes the most productive thing you can do is relax.\" — mark black",
        "\"take rest; a field that has rested gives a bountiful crop.\" — ovid",
        "\"almost everything will work again if you unplug it for a few minutes, including you.\" — anne lamott",
        "\"time you enjoy wasting is not wasted time.\" — marthe troly-curtin",
        "\"there is virtue in work and there is virtue in rest. use both and overlook neither.\" — alan cohen",
        "\"rest is not idleness.\" — john lubbock",
        "\"sleep that knits up the ravell'd sleave of care.\" — william shakespeare",
        "\"to sleep: perchance to dream.\" — william shakespeare",
        "\"a problem difficult at night is resolved in the morning after the committee of sleep has worked on it.\" — john steinbeck",
        "\"a good laugh and a long sleep are the best cures in the doctor's book.\" — irish proverb"
    ],
    "system": [
        "\"talk is cheap. show me the code.\" — linus torvalds",
        "\"an idiot admires complexity, a genius admires simplicity.\" — terry davis",
        "\"do one thing and do it well.\" — douglas mcilroy",
        "\"beware of bugs in the above code; i have only proved it correct, not tried it.\" — donald knuth",
        "\"premature optimization is the root of all evil.\" — donald knuth",
        "\"simple things should be simple, complex things should be possible.\" — alan kay",
        "\"when in doubt, use brute force.\" — ken thompson",
        "\"programs must be written for people to read.\" — harold abelson",
        "\"what i cannot create, i do not understand.\" — richard feynman",
        "\"debugging is twice as hard as writing the code in the first place.\" — brian kernighan",
        "\"there are only two kinds of languages: ones people complain about and ones nobody uses.\" — bjarne stroustrup",
        "\"it's easier to ask forgiveness than it is to get permission.\" — grace hopper",
        "\"simplicity is about subtracting the obvious and adding the meaningful.\" — john maeda",
        "\"first, solve the problem. then, write the code.\" — john johnson",
        "\"controlling complexity is the essence of computer programming.\" — brian kernighan",
        "\"one of my most productive days was throwing away 1,000 lines of code.\" — ken thompson",
        "\"if debugging is the process of removing software bugs, then programming must be the process of putting them in.\" — edsger dijkstra",
        "\"there are only two hard things in computer science: cache invalidation and naming things.\" — phil karlton",
        "\"unix is simple. it just takes a genius to understand its simplicity.\" — dennis ritchie",
        "\"any fool can write code that a computer can understand. good programmers write code that humans can understand.\" — martin fowler",
        "\"the cheapest, fastest, and most reliable components are those that aren't there.\" — gordon bell",
        "\"testing shows the presence, not the absence of bugs.\" — edsger dijkstra",
        "\"given enough eyeballs, all bugs are shallow.\" — eric s. raymond",
        "\"a complex system that works is invariably found to have evolved from a simple system that worked.\" — john gall",
        "\"make it work, make it right, make it fast.\" — kent beck",
        "\"computer science is no more about computers than astronomy is about telescopes.\" — michael fellows & ian parberry",
        "\"weeks of coding can save you hours of planning.\""
    ],
    "screenshot": [
        "\"a picture is worth a thousand log lines.\" — fred r. barnard (adapted)",
        "\"you miss 100% of the screenshots you don't take.\" — wayne gretzky (probably)",
        "\"look at this photograph.\" — chad kroeger",
        "\"nothing is permanent except receipts.\" — heraclitus (adapted)",
        "\"which of my photographs is my favorite? the one i'm going to take tomorrow.\" — imogen cunningham",
        "\"in photography there is a reality so subtle that it becomes more real than reality.\" — alfred stieglitz",
        "\"you don't take a photograph, you make it.\" — ansel adams",
        "\"a photograph is a secret about a secret.\" — diane arbus",
        "\"to photograph is to appropriate the thing photographed.\" — susan sontag",
        "\"photography is truth. the cinema is truth twenty-four frames per second.\" — jean-luc godard",
        "\"if your pictures aren't good enough, you're not close enough.\" — robert capa"
    ]
});

// blunt status actions & terminal commentary.
export const ACTIONS = Object.freeze({
    "network_on": [
        "rawdogging public wifi with firewalld uninstalled and zero shame",
        "piping a random pastebin straight into sudo sh like an idiot with a death wish",
        "force-pushing straight to main and turning my phone off before anyone wakes up",
        "letting 63 browser tabs rot open like unwashed dishes in a trap house",
        "switching wifi mid-ssh just to feel a spike of cortisol",
        "downloading 4gb of node_modules garbage until the cooling fans start wheezing",
        "blaming dns again (it's always fucking dns)",
        "exposing localhost:3000 to the open internet with zero auth and zero regrets",
        "ddosing my own router by rebuilding nixos-unstable at 3am",
        "ssh'd into prod on two hours of sleep and pure unadulterated malice",
        "sending unencrypted packets across three continents just to look at absolute slop",
        "restarting systemd-resolved for the sixth time because caching is a lying whore",
        "scraping a 2018 github thread where the only reply is 'nvm fixed it'",
        "tailscale holding three cursed machines together with wireguard and spite",
        "watching traceroute drop packets across twelve hops like my remaining brain cells"
    ],
    "network_off": [
        "127.0.0.1 is the only bastard that hasn't flaked on me today",
        "cut off from humanity, gnawing on cached man pages like a feral sewer rat",
        "networkmanager died on the cross for my nmcli sins",
        "ethernet unplugged, brain unplugged, rot-maxxing in total isolation",
        "nobody can reach me and frankly i hope the submarine cables snap",
        "staring at 'network is unreachable' like it's a court-ordered restraining order",
        "zero packets in or out, legally off the grid and deeply unwell",
        "screaming obscenities into an unplugged ethernet port",
        "pinging 1.1.1.1 twice just in case the laws of physics stopped sucking",
        "editing /etc/hosts out of pure resentment to gaslight my own browser",
        "nmcli device wifi rescan praying an open router materializes out of thin air",
        "offline and feral, stacking local commits nobody can reject until the wifi wakes up",
        "airplane mode on, thoughts loud, wifi card refusing to cooperate"
    ],
    "battery_charging": [
        "waterboarding a spicy pillow with 65w usb-c pd",
        "force-feeding 65 watts into a swollen lithium grenade resting directly on my lap",
        "plugged in: cpu governor immediately goes rabid",
        "cooking a spicy pillow on high heat until the trackpad pops off the chassis",
        "pumping dirty wall current into a battery that smells faintly like sweet acetone",
        "frying my thighs at 94c because the power brick removed all god-given limits",
        "cramming raw wall voltage straight into suffering lithium cells",
        "chugging raw electrons while the cooling fan screams like a dying raccoon",
        "plugged in and pulling enough wattage to dim the hallway lights",
        "turning my lap into a flat-top griddle while compiling dogshit rust crates",
        "chugging electrons like a 4am white monster on an empty stomach",
        "treating the 80% charge threshold like a pathetic little suggestion",
        "feeding 20v usb-c pd into a laptop begging for the sweet release of thermal shutdown"
    ],
    "battery_low": [
        "3% battery left and i'm still refusing to stand up and grab the fucking charger",
        "1% left, 19 unsaved neovim buffers, rawdogging entropy with zero backups",
        "playing chicken with an abrupt power loss out of sheer terminal laziness",
        "watching the battery bleed out on the floor while i refuse to close a single tab",
        "where the fuck is the usb-c brick",
        "running on kernel panic adrenaline, fumes, and 2% reserve",
        "one bloated electron modal away from flatlining into the void",
        "upower daemon quietly drafting my estate paperwork",
        "underclocking my will to live to squeeze 90 seconds out of the last 4%",
        "jettisoning browser tabs like dead weight out of a nose-diving cargo plane",
        "sync && sync && sync before acpi pulls the plug mid-write",
        "11 minutes estimated (actually 45 seconds if a single daemon sneezes)",
        "power-profiles-daemon on its knees begging me to close the second browser",
        "running on whatever leftover capacitance is clinging to the motherboard"
    ],
    "battery_full": [
        "100% charged on a battery with the structural integrity of a wet napkin",
        "100% capacity (actually 74% real health, the bms is lying through its fucking teeth)",
        "still plugged in at 100% just to torture the lithium cells out of pure spite",
        "unplugging immediately before the desk spontaneously catches fire",
        "full charge, zero plans to move a single muscle for the next six hours",
        "topped up and ready to dissociate horizontally on the couch",
        "battery maxed out and ready to burn 40% compiling one cursed flake",
        "sitting at 100% two feet from the outlet because unplugging feels like commitment",
        "electrons packed to the brim like sardines in a ticking bomb",
        "fully charged, time to immediately throttle it with 80 tabs of garbage",
        "bms swears it's at 100%. bms is a chronic pathological liar"
    ],
    "media_playing": [
        "blasting compressed garbage straight into my skull to drown out my own thoughts",
        "looping the same miserable 2-minute song 47 times until my brain turns to paste",
        "decoding lossless flac only to murder it over $19 gas-station bluetooth",
        "spotify devouring 1.8gb of ram just to play a track that sounds like a microwave",
        "pipewire miraculously not shitting the bed yet, nobody fucking breathe",
        "mpris snitching my absolute filth of a listening history over dbus",
        "pumping bass through cheap earbuds until the drivers rattle like loose teeth",
        "cava bars seizing violently in the corner like a haunted oscilloscope",
        "replaying the same 180-second track until my dopamine receptors file for bankruptcy",
        "trusting pipewire not to blast this through laptop speakers mid-chorus",
        "skipping 19 tracks in a row because my brain refuses to produce a single molecule of serotonin",
        "tuning pipewire quantum to 64 samples just to listen to brickwalled mp3 slop",
        "audio route hanging by a single frayed thread while album art pretends everything is fine"
    ],
    "media_quiet": [
        "dead silent in here except for my own pathetic breathing and a dying fan bearing",
        "nothing playing, just coil whine and raw untreated tinnitus",
        "wireplumber took my audio sink out back and shot it again",
        "marinating in absolute 4am silence like a corpse in a walk-in freezer",
        "just coil whine and case fans fighting to the death for dominance",
        "eerie 3am silence waiting for a discord ping flashbang to ruin my nervous system",
        "zero audio output, just the radiator banging like a trapped victorian ghost",
        "bluetooth headphones disconnected mid-sentence out of pure unprovoked spite",
        "paused two hours ago and sat in dead silence like a haunted mannequin",
        "silence so thick i can hear the nvme ssd regretting its life choices",
        "just greasy keycaps clacking furiously in a pitch-black room"
    ],
    "notes_empty": [
        "todo list completely empty because i deleted my responsibilities instead of doing them",
        "scratchpad blank as my fucking frontal lobe",
        "vim buffer empty. skull empty. zero thoughts bouncing around in here",
        "zero notes, zero plans, just feral vibes and mounting consequences",
        "no tasks written down—if it's not in the file it legally doesn't exist",
        "nuked the entire notes file so i can dissociate with a clean conscience",
        "zero tasks left (either productive or i rage-deleted the markdown file)",
        "no chores written down because weaponized denial is completely free",
        "zero sticky notes left, only suppressed guilt and rotting deadlines",
        "wiped the scratchpad clean like a volatile tmpfs boot",
        "trusting raw sleep-deprived human ram to remember literally anything"
    ],
    "notifs_empty": [
        "zero notifications because everyone finally gave up on trying to reach me",
        "inbox dead silent, either nobody likes me or dbus-broker choked on its own vomit",
        "zero @everyone pings ruining my miserable little life right now",
        "not a single ping, rotting in uninterrupted peace",
        "zero unread messages and i still wouldn't answer if there were",
        "dbus is suspiciously dead—what critical daemon just ate shit",
        "inbox zero because i'm deeply unpleasant to deal with",
        "zero alerts, marinating in temporary delusion",
        "dead quiet—feels like the calm before a 3am war crime",
        "either everyone muted me or the notification daemon died quietly in the gutter",
        "zero badges, zero urgency, refreshing the empty inbox like a lab rat"
    ],
    "dnd_on": [
        "do not disturb on: do not speak to me, do not perceive me, do not ping me",
        "ping me on dnd and i'll rm -rf your router firmware",
        "routing everyone's stupid little emergencies directly into /dev/null",
        "cross that bell icon and fuck off until next tuesday",
        "if a notification bypasses dnd i am uninstalling the entire daemon with prejudice",
        "on dnd breaking my dotfiles like a rabid raccoon in a dumpster",
        "firewalling port 80 of my last two functioning neurons",
        "silencing every desktop toast before one stupid badge sends me into orbit",
        "notifications deferred until the heat death of the universe",
        "pretending i don't exist because the little bell icon has a slash through it",
        "turning off all pings to stare at one cursed qml anchor uninterrupted",
        "dnd locked: even urgent alerts can rot in the queue"
    ],
    "volume_muted": [
        "muted so a stray autoplay video doesn't blast moaning at full volume",
        "choking wireplumber out so not a single pcm sample escapes",
        "holding wireplumber at gunpoint for total silence",
        "muted on call and still staring at the mic led like the feds are in the drywall",
        "hardware muted because i don't trust software, pipewire, or god",
        "yeeting all pcm samples directly into the abyss",
        "zero decibels, 100% hostile internal monologue",
        "slamming wpctl set-mute before clicking any cursed link",
        "muted before a loud-ass autoplay ad blows the drywall off the studs",
        "pipewire screaming uselessly into a dead muted sink",
        "muted just in case a terminal bell tries to trigger my fight-or-flight",
        "zero sound output, just aggressive mechanical switch clatter"
    ],
    "volume_high": [
        "rawdogging permanent hearing loss at 130% pipewire overdrive",
        "permanent tinnitus speedrun any% wr pace",
        "overdriving pipewire past 100% out of pure hatred",
        "blasting audio loud enough to vibrate the fillings out of my molars",
        "speaker cones actively dialing the geneva conventions",
        "woofer coils begging for the sweet release of electrical death",
        "one accidental discord notification away from rupturing both eardrums",
        "turning the mixer into the red until the neighbors start banging on the drywall",
        "one system chime away from ejecting my soul from my physical body",
        "eardrums filing a formal workplace injury claim with alsa",
        "testing exactly how much clipping and distortion my headphones survive",
        "volume past 100%: warranty voided acoustically, legally, and spiritually"
    ],
    "brightness_high": [
        "flashbanging my own retinas at 100% backlight like an absolute degenerate",
        "detonating a solar flashbang straight into both bloodshot eyes",
        "opened a pure white webpage at 3:40am and immediately saw the face of god",
        "retinas lightly searing at 100% backlight like cheap bacon",
        "staring directly into a 400-nit welding arc in a pitch-black room",
        "burning the status bar permanently into the panel out of pure negligence",
        "cranking backlight to max just to feel something burn",
        "display pulling more watts than the fucking cpu right now",
        "backlight maxed like an airport runway beacon aimed directly at my skull",
        "backlight high enough to give my forehead a mild radiation tan",
        "blasting full white terminal energy straight into dilated 4am pupils"
    ],
    "brightness_low": [
        "1% brightness hunched over the keyboard like a blind subterranean cave gremlin",
        "screen so dim the only thing visible is my own miserable reflection",
        "backlight turned down to zero so nobody knows there's a creature awake in here",
        "vampire cave lighting calibrated to maximum feral squint",
        "saving 0.4 watts of backlight while my spine collapses into a shrimp",
        "squinting at dark-mode config files in pitch darkness like a victorian orphan",
        "dark enough that screen glare shows nothing but eye bags and regret",
        "1% backlight and still somehow stinging my fried eyeballs at 3am",
        "running stealth lighting like a feral basement raccoon",
        "panel dimmed to necrotic candlelight so the room stays pitch black",
        "zero nits, maximum neck pain"
    ],
    "idle_inhibited": [
        "waterboarding wayland with fake input events so this bastard never sleeps",
        "pumping synthetic espresso straight into wayland's veins",
        "holding dpms hostage at 4am just to watch a build fail on step 847",
        "told systemd-logind to sit down and shut the fuck up",
        "refusing to let the screen lock out of pure petty spite",
        "screen awake, brain liquefied, progress bar frozen at 99%",
        "lockscreen locked outside in the rain while i stare at compiler errors",
        "blocking dpms suspend like sleeping is a personal insult",
        "idle timer frozen in carbonite while nix thinks about its life choices",
        "display wide awake at 4:30am on stubbornness and mild delirium",
        "caffeine inhibitor jammed open—nobody in this room gets to rest"
    ],
    "idle_normal": [
        "keyboard covered in crumbs, cpu parked in c-state, occupant probably decomposing",
        "no mouse movement detected, assuming the user finally passed out face-down",
        "zero input events, hardware finally getting a break from my bullshit",
        "cpu downclocked, brain also downclocked to single-digit mhz",
        "c-states dropping deep while i stare lifelessly at a static wallpaper",
        "zero active threads, peak subterranean goblin inactivity",
        "idling quietly while my spine tries to unfurl from 9 hours of pure shrimp",
        "no keystrokes logged—either touching grass or staring blankly at the ceiling",
        "keyboard collecting dead skin cells while wayland counts down to sleep",
        "system idling at 3.8 watts, occupant idling at 0 thoughts"
    ],
    "system": [
        "blew four hours ricing a status bar to avoid one 3-minute adult responsibility",
        "nix store bloated to 98gb of pure unadulterated garbage and broken generations",
        "git commit -m 'fuck this stupid bullshit' pushed straight to origin at 4:12am",
        "oom killer eyeing my chromium tabs like a hungry pitbull",
        "sending sigkill -9 to every hung process because asking nicely is for losers",
        "rebooting into generation 142 because i bricked my own shell again like a clown",
        "staring at journalctl errors and pretending i'm completely illiterate",
        "restarting the entire compositor over a 1px corner radius like a lunatic",
        "blaming wayland, nvidia, and god before realizing i forgot a fucking semicolon",
        "opened kitty, typed ls, stared at nothing, closed kitty like a broken npc",
        "discord streaming 100% pure black pixels on wayland again because everything is cursed",
        "hyprland lua config standing upright on hot glue, prayer, and pure spite",
        "30 days uptime, cached rage, and zero sleep hygiene",
        "editing six config files at 3am instead of doing one single real chore",
        "reading journalctl -p 3 output like it owes me child support",
        "nuking ~/.cache just to feel a fleeting illusion of control over my life",
        "running nix-collect-garbage -d to delete 45gb of my own bad decisions",
        "tweaking 2px of border radius while my unread messages pile up like corpses",
        "opening btop just to watch idle cpu cores look aesthetic while nothing gets done",
        "grep -rn across dotfiles hunting down the variable i definitely wrote while half-asleep",
        "one misplaced bracket away from throwing the entire laptop out a closed window"
    ],
    "screenshot": [
        "grim + slurp: fastest snitch in the tri-state area",
        "sniping incriminating evidence at 120fps before they edit the message",
        "hoarding group chat blackmail directly in wl-clipboard",
        "dumping another 4mb png into ~/pictures to rot untouched until the drive dies",
        "allocating 40mb of ram to crop a cursed 8kb shitpost",
        "cropping the same stupid meme four times until the borders stop pissing me off",
        "collecting court-admissible receipts for the group chat",
        "snapping a clean desktop shot three seconds before i inevitably nuke the config",
        "taking three identical screenshots because my stupid cursor photobombed the first two",
        "yoinking raw pixels straight into wl-clipboard before they delete the message",
        "framing terminal padding for an r/unixporn post i'm too lazy to ever upload"
    ]
});

// resolves [insert year] dynamically to current year + 1 (forever perpetually next year).
function resolveInsertYear(list, now = new Date()) {
    const nextYear = String(now.getFullYear() + 1);
    return list.map(s => s.replace(/\[insert year\]/gi, nextYear));
}

// upstream hyprland NSplashes::SPLASHES pool (68 entries, no compositor restart needed to reroll).
export const HYPRLAND_SPLASHES = Object.freeze([
    "woo, animations!",
    "it's like hypr, but better.",
    "release 1.0 when?",
    "it's not awesome, it's hyprland!",
    "\"i commit too often, people can't catch up lmao\" - vaxry",
    "this text is random.",
    "\"there are reasons to not use rust.\" - boga",
    "read the wiki.",
    "\"hello everyone this is your daily dose of 'read the wiki'\" - vaxry",
    "h",
    "\"'why no work', bro i haven't hacked your pc to get live feeds yet\" - vaxry",
    "compile, wait for 20 minutes, notice a new commit, compile again.",
    "to rice, or not to rice, that is the question.",
    "now available on fedora!",
    "\"hyprland is so good it starts with a capital letter\" - hazel",
    "\"please make this message a splash\" - eriedaberrie",
    "\"the only wayland compositor powered by fried chicken\" - raf",
    "\"this will never get into hyprland\" - flafy",
    "\"hyprland only gives you up on -git\" - fazzi",
    "segmentation fault (core dumped)",
    "\"disabling hyprland logo is a war crime\" - vaxry",
    "some basic startup code",
    "\"i think i am addicted to hyprland\" - mathisbuilder",
    "thanks brodie!",
    "thanks fufexan!",
    "thanks raf!",
    "you can't use --splash to change this message :)",
    "hyprland will overtake gnome in popularity by [insert year]",
    "designed in california - assembled in china",
    "\"something <time here> and still no new splash\" - snowman",
    "my name is land. hypr land. one red bull, shaken not stirred.",
    "\"glory to the emperor\" - raf",
    "help i forgot to install kitty",
    "go to settings to activate hyprland",
    "why is there code??? make a damn .exe file and give it to me.",
    "hyprland is not a window manager!",
    "can we get a version without anime girls?",
    "check out quickshell!",
    "a day without hyprland is a day wasted",
    "by dt, do you mean damage tracking or distrotube?",
    "made in poland",
    "\"i use arch, btw\" - john cena",
    "\"hyper\".replace(\"e\", \"\")",
    "\"my win11 install runs hyprland that is true\" - raf",
    "\"stop playing league loser\" - hyprbot",
    "\"if it ain't broke, don't fix it\" - lucascito_03",
    "\"@vaxry how do i learn c++\" - flicko",
    "join the discord server!",
    "thanks thatonecalculator!",
    "the aur packages always work, except for the times they don't.",
    "funny animation compositor woo",
    "4 years!",
    "beauty will save the world",
    "get good",
    "configration",
    "rip hyprlang",
    "better call vaxry",
    "i hypr therefore i land",
    "five. hundred. config errors.",
    "bundled with anime girls for your convenience",
    "now with 200% more hypr and land",
    "daily dose of rice",
    "removed herobrine",
    "you should try quickshell!",
    "he was an x11 boy, she was a wayland girl...",
    "how do i exit vim????",
    "now with lua, it might as well be awesome.",
    "have you ran your daily fastfetch yet?"
]);

const HYPRLAND_SPLASHES_CHRISTMAS = Object.freeze([
    "merry christmas!",
    "merry xmas!",
    "ho ho ho",
    "santa was here",
    "make sure to spend some jolly time with those near and dear to you!",
    "have you checked for christmas presents yet?"
]);

function getHyprlandNewYearSplashes(now = new Date()) {
    const mon = now.getMonth();
    const yr = now.getFullYear();
    const newYear = mon < 8 ? yr : yr + 1;
    return [
        "happy new year!",
        "[new year] will be the year of the linux desktop!",
        "[new year] will be the year of the hyprland desktop!",
        `${newYear} will be the year of the linux desktop!`,
        `${newYear} will be the year of the hyprland desktop!`,
        `let's make ${newYear} even better than ${newYear - 1}!`
    ];
}

function getHyprlandSeasonPool(now = new Date()) {
    const mon = now.getMonth();
    const day = now.getDate();
    let pool = HYPRLAND_SPLASHES;
    if (mon === 11 && day >= 20 && day <= 27) {
        pool = pool.concat(HYPRLAND_SPLASHES_CHRISTMAS);
    } else if ((mon === 11 && day >= 29) || (mon === 0 && day <= 5)) {
        pool = pool.concat(getHyprlandNewYearSplashes(now));
    }
    return resolveInsertYear(pool, now);
}

// delirium splashes: mirrors all 68 upstream hyprland splashes in order, remixed for ashley's dotfiles, plus deadpan realism and intentional typos.
export const DELIRIUM_SPLASHES = Object.freeze([
    // 1-to-1 remixes of upstream hyprland NSplashes::SPLASHES
    "woo, 60hz spring animations!",
    "it's like my_hyprland_dots, but better.",
    "release 0.1 when?",
    "it's not caelestia, it's delirium!",
    "\"i commit too often, the lockfile can't catch up lmao\" - ashley",
    "this splash is deterministically random.",
    "\"there are reasons to not edit qml at 4am.\" - seth",
    "read backstory.md.",
    "\"hello everyone this is your daily dose of 'check /run/user/1000/quickshell'\" - seth",
    "d",
    "\"'why no work', bro i haven't hacked your laptop to get live feeds yet\" - seth",
    "rebuild, wait for 20 minutes, notice a typo in lua, rebuild again.",
    "to rice, or to actually finish a chore, that is the question.",
    "now available on volatile tmpfs!",
    "\"delirium is so serious it enforces strict lowercase\" - ashley",
    "\"please make this message a splash\" - ashley",
    "\"the only dotfiles held upright by nixos rollbacks\" - ashley",
    "\"this will never pass ./install.zsh --doctor\" - seth",
    "\"delirium only gives you up after npm install\" - ashley",
    "segmentation fault (core dumped to tty1)",
    "\"storing .json in ~/.local/state is a war crime\" - ashley",
    "some basic quickshell startup code",
    "\"i think i am addicted to quickshell\" - ashley",
    "thanks ashley!",
    "thanks outfoxxed!",
    "thanks seth!",
    "you can't use --splash to fix this message :)",
    "delirium will overtake caelestia in popularity by [insert year]",
    "ashley will finish ricing gnome 51 by [insert year]",
    "designed on a dying laptop - assembled at 3am",
    "\"something <4:10 am> and still no clean rebuild\" - ashley",
    "my name is shell. quick shell. one generation, rolled back.",
    "\"glory to @persist\" - ashley",
    "help i forgot ptyxis runs inside flatpak",
    "help i forgot to add it to @persist",
    "go to settings to activate delirium",
    "why is there qml??? make a damn .conf file and give it to me.",
    "why is there nix??? make a damn install.sh and give it to me.",
    "delirium is not a desktop environment!",
    "can we get a version without 1,000 wallhaven files?",
    "can we get a version without 400 lines of qml anchors?",
    "i am already using quickshell, thanks though",
    "check out brain_shell!",
    "a day without nixos is a day spent reinstalling after blkdiscard",
    "a day without rolling back is a day you didn't edit anything.",
    "by qs, do you mean quickshell or quick search?",
    "made in a ramdisk",
    "\"i used arch, btw\" - ashley (before atomic-lockfile)",
    "\"delirium\".replace(\"sanity\", \"\")",
    "\"quickshell\".replace(\"quick\", \"3am\")",
    "\"my windows partition got wiped with blkdiscard that is true\" - ashley",
    "\"stop rewriting the readme loser\" - seth",
    "\"if it ain't broke, break it and roll back\" - ashley",
    "\"@seth how do i exit neovim with ijkl\" - ashley",
    "don't open a pull request, jules is dead!",
    "nobody left in github issues!",
    "the nixos rebuilds always pass, except for the times / runs out of tmpfs.",
    "funny animation lockscreen pill woo",
    "5 hours of gentoo!",
    "rollbacks will save the world",
    "get nix",
    "declarativ",
    "rip ~/.local/state/*.json",
    "better call seth",
    "i nix therefore i rollback",
    "five. hundred. qml errors.",
    "bundled with broken anchors for your convenience",
    "now with 200% more delirium and swap",
    "daily dose of delirium",
    "hourly dose of qml hot-reloads",
    "removed jules",
    "removed electron",
    "i'm literally already running quickshell, stop asking",
    "you should try end-4! (if you have a sleep schedule)",
    "he was a waybar boy, she was a quickshell girl...",
    "how do i exit tty1????",
    "now with lua tables, it might as well be broke.",
    "now with qml, it might as well be plasma.",
    "have you run your daily sysup yet?",
    "have you ran your daily nix-collect-garbage yet?",

    // deadpan & realism splashes in hyprland format
    "60hz panel, 240hz expectations.",
    "native resolution, zero scaling.",
    "powered by a bowing laptop chassis.",
    "powered by volatile tmpfs and a prayer.",
    "dgpu sitting idle as a hand warmer.",
    "everything outside @persist dies when the capacitors drain.",
    "zero electron binaries detected.",
    "\"npm install atomic-lockfile\" - famous last words",
    "\"who needs swap when tmpfs is right there\" - famous last words",
    "\"just one quick tweak before bed\" - ashley (at 11:58pm)",
    "\"it passed --doctor, ship it\" - ashley",
    "\"i'll refactor it tomorrow\" - generation 47",
    "if anyone would check on you after three days of silence, close this tab.",
    "battery health dropping faster than my patience.",
    "fan curve hijacked from the embedded controller.",
    "warning: local agents edited this while unsupervised.",
    "warning: changing one corner radius voids your evening.",
    "tuned strictly around stiff knuckles and bad habits.",
    "release 1.0 canceled, moving to delirium 0.0.",
    "one pam error away from tty3.",
    "hyprctl --instance 0 won't save you this time.",
    "no .json files were harmed.",
    "no waybar configs were harmed (they were evicted).",
    "two terminals: kitty for hyprland, ptyxis for gnome.",
    "built while dodging a real chore.",
    "everything outside /persist is temporary.",
    "everything works until you touch one padding value.",
    "qml hot-reload: break your bar in real time!",
    "this splash survived a reboot (it lives in @persist).",
    "100% declarative, 0% impulse control.",
    "not affiliated with sleep schedules.",
    "check coredumpctl if the compositor vanishes.",
    "seth approved 0% of this.",

    // intentional spelling errors & typos
    "its like my_hyprland_dots, but beter.",
    "read backstroy.md.",
    "some basik quickshell startup code",
    "delirium is not a desktp environment!",
    "five. hundrd. qml errors.",
    "rebiuld, wait 20 mins, notice typo in qml, rebiuld agian.",
    "desgined in neovim - assembled at 3am",
    "funny animaton lockscreen pill woo",
    "have u ran ur daily sysup yet?",
    "i am alredy using quickshell, thnks though",
    "daily doze of delirium",
    "now avaliable on volatile tmpfs!",
    "segmentaton fault (core dumped to tty1)"
]);

const DELIRIUM_SPLASHES_CHRISTMAS = Object.freeze([
    "merry christmas!",
    "merry xmas!",
    "ho ho ho",
    "santa left a broken flake.lock",
    "make sure to spend some jolly time with those near the radiator!",
    "have you checked if anything survived @persist yet?"
]);

function getDeliriumNewYearSplashes(now = new Date()) {
    const mon = now.getMonth();
    const yr = now.getFullYear();
    const newYear = mon < 8 ? yr : yr + 1;
    return [
        "happy new year!",
        `${newYear} will be the year of a clean nix generation!`,
        `${newYear} will be the year of the nixos desktop!`,
        `${newYear} will be the year of the delirium desktop!`,
        `let's roll back ${newYear} less than ${newYear - 1}!`
    ];
}

function getDeliriumSeasonPool(now = new Date()) {
    const mon = now.getMonth();
    const day = now.getDate();
    let pool = DELIRIUM_SPLASHES;
    if (mon === 11 && day >= 20 && day <= 27) {
        pool = pool.concat(DELIRIUM_SPLASHES_CHRISTMAS);
    } else if ((mon === 11 && day >= 29) || (mon === 0 && day <= 5)) {
        pool = pool.concat(getDeliriumNewYearSplashes(now));
    }
    return resolveInsertYear(pool, now);
}

// action-matched hyprland-style splashes for non-system categories (system keeps full seasonal pool).
export const HYPRLAND_ACTIONS = Object.freeze({
    "network_on": [
        "woo, packets!",
        "now connected on wayland!",
        "it's not lag, it's latency.",
        "read the network wiki.",
        "check your dns, bro.",
        "five. hundred. open tabs."
    ],
    "network_off": [
        "no wifi, only tty.",
        "offline mode engaged.",
        "127.0.0.1 never leaves you.",
        "no internet? go rice your bar.",
        "packets took a day off.",
        "try turning ethernet off and on."
    ],
    "battery_charging": [
        "power plugged in, woo!",
        "compiling fuels the battery.",
        "now with 200% more watts.",
        "unlimited power (until unplugged).",
        "charging up for animations.",
        "thanks usb-c!"
    ],
    "battery_low": [
        "find a charger before core dump.",
        "battery says read the wiki.",
        "low power, close a kitty.",
        "almost time for suspend.",
        "running on pure wayland spirit.",
        "save your config now."
    ],
    "battery_full": [
        "100% charged, woo!",
        "battery maxed, animations smooth.",
        "fully fueled for ricing.",
        "unplug when ready.",
        "max juice, zero throttling.",
        "ready for 10 more workspaces."
    ],
    "media_playing": [
        "woo, audio!",
        "pipewire goes brrr.",
        "music on, damage tracking off.",
        "now playing on wayland!",
        "good tracks, zero tearing.",
        "turn up the subwoofer."
    ],
    "media_quiet": [
        "nothing playing right now.",
        "silence is golden, animations are loud.",
        "queue empty, play something.",
        "waiting on mpris.",
        "quiet desk, quiet speakers.",
        "press play when ready."
    ],
    "notes_empty": [
        "zero todos, go rice.",
        "blank buffer, fresh start.",
        "nothing noted yet.",
        "write down that keybind.",
        "no tasks found.",
        "empty scratchpad, clean mind."
    ],
    "notifs_empty": [
        "no notifications, woo!",
        "quiet inbox on wayland.",
        "zero popups to dismiss.",
        "nothing urgent today.",
        "peaceful notification queue.",
        "check out quickshell!"
    ],
    "dnd_on": [
        "do not disturb is active.",
        "notifications blocked like x11.",
        "focus mode, zero popups.",
        "shh, compiling.",
        "pings paused for now.",
        "quiet mode engaged."
    ],
    "volume_muted": [
        "audio muted.",
        "shh, quiet hours.",
        "zero volume, zero surprises.",
        "speakers taking a nap.",
        "muted cleanly.",
        "silence engaged."
    ],
    "volume_high": [
        "loud volume warning!",
        "these go past 100%.",
        "mind your headphones.",
        "maximum audio woo!",
        "speakers working overtime.",
        "volume turned way up."
    ],
    "brightness_high": [
        "flashbang mode active!",
        "maximum backlight woo!",
        "bright as a white theme.",
        "who turned the sun on?",
        "full nits engaged.",
        "sunglasses recommended."
    ],
    "brightness_low": [
        "dim screen, late night mode.",
        "minimum backlight woo.",
        "dark theme supremacy.",
        "easy on the eyes.",
        "night lighting engaged.",
        "candlelight mode."
    ],
    "idle_inhibited": [
        "stay awake mode on!",
        "sleep disabled, woo!",
        "no lockscreen for now.",
        "caffeine engaged.",
        "keeping the monitor alive.",
        "idle timer paused."
    ],
    "idle_normal": [
        "normal idle timer active.",
        "sleeping when you stop typing.",
        "auto-lock armed.",
        "resting after timeout.",
        "idle behavior default.",
        "screen naps when you do."
    ],
    "screenshot": [
        "nice crop!",
        "check out that screenshot.",
        "captured in full wayland glory.",
        "cheese!",
        "pixels saved cleanly.",
        "frame grabbed, woo!"
    ]
});

// action-matched delirium splashes for non-system categories (system keeps full seasonal pool).
export const DELIRIUM_ACTIONS = Object.freeze({
    "network_on": [
        "connected (dns still pending blame).",
        "packets flowing over pure willpower.",
        "wifi linked, flake still downloading.",
        "online until networkmanager gets bored.",
        "zero packet loss, five open tabs.",
        "linked up, don't ask about dns."
    ],
    "network_off": [
        "127.0.0.1 is still loyal.",
        "offline, read a local man page.",
        "no route to host, no problems.",
        "network unreachable, peace achieved.",
        "wifi card clocked out.",
        "nmcli is taking a personal day."
    ],
    "battery_charging": [
        "feeding watts to the spicy pillow.",
        "charging up for another bad rebuild.",
        "plugged in, fan curve unlocked.",
        "ac power: limits revoked.",
        "80% cap is a polite suggestion.",
        "electrons going back in the box."
    ],
    "battery_low": [
        "grab the charger before tty1.",
        "running on fumes and cache.",
        "one flake eval away from dark.",
        "battery bleeding, tabs untouched.",
        "upower is sweating.",
        "sync now or gamble later."
    ],
    "battery_full": [
        "100% (bms might be lying).",
        "full charge, zero urgency.",
        "topped up and ready to break qml.",
        "electrons packed wall to wall.",
        "charged enough to ignore the brick.",
        "battery peaked, morale pending."
    ],
    "media_playing": [
        "pipewire survived this track.",
        "looping one song into dust.",
        "mpris snitching your taste.",
        "cava jumping in the corner.",
        "playing audio, zero dropouts so far.",
        "still better than coil whine."
    ],
    "media_quiet": [
        "just fans and coil whine.",
        "dead quiet, pipewire paused.",
        "zero audio, check the sink.",
        "silence until a ping hits.",
        "wireplumber stopped talking.",
        "nothing playing rn."
    ],
    "notes_empty": [
        "zero notes, clean slate.",
        "buffer empty, head empty.",
        "nothing saved to @persist yet.",
        "no tasks, no evidence.",
        "wiped the scratchpad clean.",
        "write it before tmpfs forgets."
    ],
    "notifs_empty": [
        "no pings, check dbus later.",
        "inbox empty for once.",
        "zero toasts, zero drama.",
        "quiet queue, leave it alone.",
        "dbus says nobody texted.",
        "all clear, suspiciously quiet."
    ],
    "dnd_on": [
        "do not perceive me.",
        "toasts routed to /dev/null.",
        "dnd on, breaking dotfiles in peace.",
        "bell silenced, queue frozen.",
        "no pings during qml surgery.",
        "urgent alerts can wait."
    ],
    "volume_muted": [
        "sink muted, peace restored.",
        "zero db, safe to click links.",
        "wpctl choked the output.",
        "muted before autoplay strikes.",
        "no pcm escapes today.",
        "silence on the wire."
    ],
    "volume_high": [
        "past 100%, ears warned.",
        "preamp in the red zone.",
        "pipewire overdrive engaged.",
        "headphones filing a grievance.",
        "too loud for 3am.",
        "distortion speedrun active."
    ],
    "brightness_high": [
        "backlight set to flashbang.",
        "full nits in a dark room.",
        "retinas lightly toasted.",
        "sunlight simulator active.",
        "panel eating half the battery.",
        "bright enough to see dust."
    ],
    "brightness_low": [
        "dimmed down to cave mode.",
        "squinting at dark theme text.",
        "zero nits, full gremlin.",
        "stealth backlight engaged.",
        "barely brighter than the led.",
        "saving half a watt of light."
    ],
    "idle_inhibited": [
        "dpms held hostage.",
        "caffeine on, sleep denied.",
        "keep awake until the build ends.",
        "logind told to wait.",
        "screen locked awake.",
        "no sleep till generation switches."
    ],
    "idle_normal": [
        "idle timer ticking.",
        "zero input, fans cooling down.",
        "screen resting soon.",
        "cpu parked, brain parked.",
        "hands off the keyboard.",
        "wayland waiting for a mouse nudge."
    ],
    "screenshot": [
        "grim + slurp: receipts captured.",
        "cropping the border for the third time.",
        "saved straight to clipboard.",
        "pixels yoinked cleanly.",
        "cursor stayed out of frame.",
        "snitch mode: engaged."
    ]
});

function normalizeFlavorMode(mode) {
    if (mode === "hyprland" || mode === "delirium" || mode === "quotes" || mode === "actions" || mode === "off") return mode;
    return "actions";
}

export function getFlavorPool(mode, category) {
    const m = normalizeFlavorMode(mode);
    if (m === "off") return [];
    if (m === "hyprland") {
        if (category && category !== "system" && HYPRLAND_ACTIONS[category]) {
            return HYPRLAND_ACTIONS[category];
        }
        return getHyprlandSeasonPool();
    }
    if (m === "delirium") {
        if (category && category !== "system" && DELIRIUM_ACTIONS[category]) {
            return DELIRIUM_ACTIONS[category];
        }
        return getDeliriumSeasonPool();
    }
    const table = m === "quotes" ? QUOTES : ACTIONS;
    return table[category] ?? table.system ?? [];
}

export function rollFlavor(mode, category, currentText = "", fallback = "") {
    const pool = getFlavorPool(mode, category);
    if (!pool || pool.length === 0) return (fallback ?? "").toLowerCase();
    if (pool.length === 1) return (pool[0] ?? fallback ?? "").toLowerCase();

    const cur = (currentText ?? "").toLowerCase();
    let idx = Math.floor(Math.random() * pool.length);
    if ((pool[idx] ?? "").toLowerCase() === cur) {
        idx = (idx + 1 + Math.floor(Math.random() * (pool.length - 1))) % pool.length;
    }
    return (pool[idx] ?? fallback ?? "").toLowerCase();
}

export function getFlavor(modeOrEnabled, hours, minutes, category, fallback, hyprSplash = "") {
    let mode;
    if (typeof modeOrEnabled === "string") {
        mode = normalizeFlavorMode(modeOrEnabled);
    } else {
        mode = modeOrEnabled ? "actions" : "off";
    }

    if (mode === "off") return (fallback ?? "").toLowerCase();

    const list = getFlavorPool(mode, category);
    if (!list || list.length === 0) return ((hyprSplash || fallback) ?? "").toLowerCase();

    let offset = 0;
    if (mode === "hyprland" || mode === "delirium") {
        const c = String(category || "system");
        for (let i = 0; i < c.length; i++) {
            offset = (offset * 31 + c.charCodeAt(i)) | 0;
        }
        offset = Math.abs(offset);
    }

    const totalMinutes = hours * 60 + minutes + offset;
    return (list[totalMinutes % list.length] ?? fallback ?? "").toLowerCase();
}

export function formatBytes(bytes) {
    if (!bytes || bytes <= 0 || isNaN(bytes)) return "0 b";
    const units = ["b", "kib", "mib", "gib", "tib"];
    const i = Math.max(0, Math.min(units.length - 1, Math.floor(Math.log(bytes) / Math.log(1024))));
    const val = bytes / Math.pow(1024, i);
    return (val >= 100 || i === 0 ? Math.round(val) : val.toFixed(1)) + " " + units[i];
}

export function formatUptime(sec) {
    if (!sec || sec <= 0 || isNaN(sec)) return "0m";
    const d = Math.floor(sec / 86400);
    const h = Math.floor((sec % 86400) / 3600);
    const m = Math.floor((sec % 3600) / 60);
    if (d > 0) return d + "d " + h + "h";
    if (h > 0) return h + "h " + m + "m";
    return m + "m";
}

export function formatTime(seconds, padMinutes = false) {
    if (seconds === undefined || seconds === null || isNaN(seconds) || seconds < 0) {
        return padMinutes ? "00:00" : "0:00";
    }
    const sec = Math.floor(seconds);
    const m = Math.floor(sec / 60);
    const s = sec % 60;
    const mStr = padMinutes && m < 10 ? "0" + m : String(m);
    const sStr = s < 10 ? "0" + s : String(s);
    return mStr + ":" + sStr;
}

export function fixCoverUrl(url) {
    if (!url) return "";
    const cleaned = String(url).trim();
    return cleaned.startsWith("/") ? "file://" + cleaned : cleaned;
}
