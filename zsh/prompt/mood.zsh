# reactive kaomoji expressions and terminal mood/banter state engine
_gp_mood() {
    emulate -L zsh
    unsetopt xtrace
    local set="${(L)KAOMOJI_SET:-cute}"
    if (( _GP_ASCII )) && [[ "$set" != (none|off|disabled|false) ]]; then
        set="ascii"
    fi

    local -i slow_min=5
    if [[ "${PROMPT_SLOW_MIN-}" == <-> ]]; then
        slow_min=$(( 10#$PROMPT_SLOW_MIN ))
        (( slow_min < 1 )) && slow_min=1
    fi

    # resolve signal name portably across linux/macos/bsd via zsh's 1-indexed signals array
    local sig_name=""
    if (( _GP_EXIT > 128 && _GP_EXIT < 192 )); then
        local -i sig_idx=$(( _GP_EXIT - 127 ))
        if (( sig_idx >= 2 && sig_idx <= ${#signals} )); then
            sig_name="${signals[$sig_idx]}"
        fi
    fi

    local -i _prev_exit="${_GP_PREV_EXIT:-0}" _was_fixed="${_GP_WAS_FIXED:-0}"
    if (( _GP_RAN )); then
        _was_fixed=$(( _prev_exit != 0 && _GP_EXIT == 0 ? 1 : 0 ))
        typeset -gi _GP_PREV_EXIT=$_GP_EXIT
        typeset -gi _GP_WAS_FIXED=$_was_fixed
    fi

    local state=happy key
    local -a faces words

    if (( EUID == 0 )); then
        state=root
    elif (( _GP_EXIT == 130 )) || [[ "$sig_name" == INT ]]; then
        state=cancelled
    elif (( _GP_TSTP_EXIT > 0 && _GP_EXIT == _GP_TSTP_EXIT && ${#jobstates} > 0 )); then
        state=suspended
    elif (( _GP_EXIT == 127 )); then
        state=notfound
    elif [[ "$sig_name" == (KILL|SEGV|ABRT|BUS|FPE|ILL) ]]; then
        state=crash
    elif (( _GP_EXIT != 0 )); then
        state=error
    elif (( _GP_CONFLICT )); then
        state=conflict
    elif (( _GP_ELAPSED >= slow_min )); then
        state=slow
    elif (( _was_fixed )); then
        state=fixed
    elif (( _GP_DIRTY )); then
        state=dirty
    fi

    # zero-fork posix clock read for time-reactive banter
    local -i _hr=-1 _dow=0
    local _mmdd=""
    if (( $+EPOCHSECONDS )); then
        local _hr_raw="" _dow_raw="" _now="${_GP_NOW:-$EPOCHSECONDS}"
        builtin strftime -s _hr_raw "%H" "$_now" 2>/dev/null || _hr_raw=""
        builtin strftime -s _dow_raw "%u" "$_now" 2>/dev/null || _dow_raw=""
        builtin strftime -s _mmdd "%m-%d" "$_now" 2>/dev/null || _mmdd=""
        [[ "$_hr_raw" == [0-9][0-9] ]] && _hr=$(( 10#$_hr_raw ))
        [[ "$_dow_raw" == [1-7] ]] && _dow=$(( 10#$_dow_raw ))
    fi

    local _tkey=""
    if (( _dow == 5 )); then
        _tkey=":fri"
    elif [[ "$_mmdd" == (12-31|01-01) ]]; then
        _tkey=":ny"
    elif (( _hr >= 0 && _hr < 5 )); then
        _tkey=":night"
    elif (( _dow == 1 && _hr >= 6 && _hr < 12 )); then
        _tkey=":mon"
    elif (( _dow == 7 && _hr >= 18 )); then
        _tkey=":sun"
    fi

    key="${set}:${state}${_tkey}"
    if [[ "$key" == "$_GP_MOOD_KEY" && ( -n "$_GP_FACE" || -n "$_GP_BANTER" ) ]] &&
       (( ! _GP_RAN )); then
        return 0
    fi
    _GP_MOOD_KEY="$key"

    case "$state" in
        root)
            faces=(
                '(ಠ_ಠ)' '(눈_눈)' '(¬_¬ )' '(⚆_⚆)'
                '(◉_◉)' '(‡▼益▼)' '(◎_◎;)' '(⊙_◎)'
            )
            words=(
                'files do not have plot armor'
                'god mode. mortal judgment.'
                'one typo away from a fresh install'
                'no guardrails, just vibes'
                'the kernel is sweating'
                'uid 0: even rm -I is squinting'
                'everything works cleanly until /etc catches fire'
                'sudo failed? no, you just went straight root'
                'handle with oven mitts'
                'zero permission prompts, maximum regret potential'
                'chroot energy'
                'one stray space away from reinstalling on tmpfs'
                'one misplaced slash and this box becomes a warm paperweight'
                'nothing between your muscle memory and /dev/nvme0n1'
                'the filesystem is naked and you have shaky hands'
                'uid 0: your last backup was a lie you told yourself in march'
                'rm does not ask if you are emotionally stable right now'
                'every keystroke carries the weight of a live grenade'
                'one fat-fingered glob away from staring at grub rescue'
                'root shell open. nobody is coming to save /var.'
                'the partition table can smell your confidence slipping'
                'one wrong redirect and /etc/passwd is 0 bytes of silence'
            )
            ;;
        cancelled)
            faces=(
                '(￣▽￣)ゞ' '( ._.)' '(；￣Д￣)'
                '(・_・;)' '(;° ロ°)' 'ヽ(°〇°)ﾉ'
            )
            words=(
                'tactical retreat'
                'we saw nothing'
                'actually never mind'
                'changed my mind, valid'
                'pretend that never happened'
                'sigint saved the day'
                'bailed cleanly before it ran'
                'aborted mission at the last millisecond'
                'ctrl+c reflexes still undefeated'
                'rethinking my life choices mid-prompt'
                'canceled cleanly, zero casualties'
                'pulled the cord before it could finish the sentence'
                'killed it mid-breath. good. it knew too much.'
                'finger hit ctrl+c faster than your brain formed the thought'
                'choked the process out in the hallway before anyone noticed'
                'aborted. whatever that was about to overwrite lives today.'
                'panicked at the exact right millisecond'
                'yanked the leash before it bit something expensive'
                'murdered a child process and kept walking'
                'you flinched. probably saved the disk.'
                'strangled in userspace, no body left behind'
                'killed the headless test before it spawned another orphan'
            )
            ;;
        suspended)
            faces=(
                '(－_－) zzZ' '(￣ω￣;)' '( ˘_˘ )' '(・_・)ノ'
            )
            words=(
                'frozen in carbonite until you remember it in four hours'
                'shoved into the background closet with the forgotten jobs'
                'stopped mid-sentence. it will sit there rotting in RAM.'
                'ctrl+z: emotional avoidance for unix processes'
                'left hanging in job control purgatory'
                'you will forget to fg this and wonder why the lockfile is held'
                'paused the bleeding, did not close the wound'
                'tucked in the basement until zsh yells about stopped jobs'
            )
            ;;
        notfound)
            faces=(
                '(・_・?)' '(⊙_⊙?)' '(・・?)'
                '(o_O?)' '(°ロ°)?' '(ﾟДﾟ;)?'
            )
            words=(
                'never heard of her'
                'typo or hallucination?'
                'bestie that is not a command'
                'you just made that up'
                'keyboard smash detected'
                'nixpkgs probably does not have that either'
                '127: pure wishful thinking'
                'fast fingers, wrong keys'
                'is that an alias you forgot to write?'
                'phantom binary strikes again'
                'zsh checked $PATH twice and shrugged'
                'your fingers typed a word that never existed in any epoch'
                'that binary died years ago or never left your skull'
                'stroke-grade spelling. $PATH is filing a restraining order.'
                'searched every bin dir and found only your hubris'
                'is this command in the room with us right now'
                'muscle memory from a machine you wiped three years ago'
                '127: pure phonetic sludge'
                'not a builtin, not an alias, not a cry for help either'
                'your keyboard is translating wet static into argv[0]'
                'tried to exec a hallucination and the kernel laughed'
                'checked $PATH twice. maybe it lives in a nix-shell you forgot.'
            )
            ;;
        crash)
            faces=(
                '(✖_✖)' '(×_×;)' '(╯°益°)╯彡┻━┻' '(☉_☉)'
                '((;ﾟДﾟ))' '(ᗒᗣᗕ)' '＼(º □ º l|l)/'
            )
            words=(
                'the kernel took it behind the shed and put a bullet in it'
                'dereferenced the void and the void bit back'
                'oom killer walked in, picked a favorite, snapped its neck'
                'invalid memory access. your pointers are feral.'
                'dumped core all over the floor like a sick dog'
                'killed by signal. not even allowed to flush stdout first.'
                'the MMU watched you step off the cliff and did not blink'
                'signal death. no cleanup, no goodbye, just a chalk outline.'
                'memory corruption with the integrity of wet drywall'
                'executed an illegal instruction and got vaporized on sight'
            )
            ;;
        error)
            faces=(
                '(╯°□°)╯︵ ┻━┻' '(ಥ_ಥ)' '(╥﹏╥)' '(ノಠ益ಠ)ノ'
                '(╬°益°)' '(✖╭╮✖)' '(つ◉益◉)つ' 'ʕノ•ᴥ•ʔノ ︵ ┻━┻'
            )
            words=(
                'that was character development'
                'computer says no'
                'the plot thickens'
                'well shit'
                'skill issue (affectionate)'
                'certified oopsie'
                'bold move. did not pay off.'
                'the audacity of this exit code'
                'run it again with the exact same args, surely it changes'
                'non-zero exit, zero accountability'
                'something somewhere dropped a trace'
                'broken cleanly enough to look intentional'
                'it compiled in my head'
                'time to run why and pretend this was planned'
                'it bled out on stderr and left you holding the exit code'
                'failed with the dignity of a wet cardboard box'
                'somewhere a C programmer in 1994 is laughing at that trace'
                'your assumptions were wrong and the machine took it personally'
                'that command died face down in the dirt'
                'stderr is a crime scene and your prints are on every line'
                'maybe stare at the exact same error another forty minutes'
                'broken in a way that suggests personal malice'
                'nothing learned, nothing fixed, exit status still bleeding'
                'the machine rejected your offering and spat on your shoes'
                'you are negotiating with a brick wall that returns 1'
                'the logs know what you did and they are not forgiving you'
                'probably forgot to restart the app after switch-to-configuration.'
                'css loaded cleanly. the wrong theme priority won anyway.'
                'zero warnings on stderr just means the bug is visual.'
            )
            ;;
        conflict)
            faces=(
                '(ง •̀_•́)ง' '(⊙_⊙;)' '(ಠ益ಠ)'
                '(ﾟДﾟ;≡;ﾟДﾟ)' '(҂‾ ▵‾)︻デ═一' '(⊙言⊙)'
            )
            words=(
                'git chose violence'
                'pick a timeline'
                'both sides brought receipts'
                'merge drama'
                'reality has forked'
                'two branches enter, one survives'
                '<<<<<<< HEAD is starring back'
                'rebase looked friendly until five seconds ago'
                'nobody leaves until every marker is resolved'
                'three-way merge, zero winners'
                'two histories collided at 90mph and left parts in the diff'
                'git handed you a hacksaw and asked which half gets to live'
                'the merge markers are multiplying like mold in drywall'
                'both branches think they are the real one. kill one.'
                'blood on the index. resolve it or nuke it from orbit.'
                'touched the same four lines twice and tore spacetime open'
                'git status smells like burnt copper and bad decisions'
                'accept ours, accept theirs, accept that you caused this'
                'unmerged paths staring back like teeth in the dark'
                'the rebase stalled in the middle of the intersection'
                'two matugen hooks raced the same lockfile and lost.'
            )
            ;;
        slow)
            faces=(
                '(－_－) zzZ' '(눈_눈)' '(∪｡∪)｡｡｡zzZ'
                '(；一ω一)' '( ˘_˘ ) zzZ' '(－_ლ)'
            )
            words=(
                'finally'
                'a geological event'
                'took three business days'
                'did it walk there?'
                'thought we froze ngl'
                'welcome back from the void'
                'half of nix eval time right there'
                'watched paint dry waiting on stdout'
                'longest command since the last rebuild'
                'glad you survived the loading screen'
                'my grandchildren asked when it would exit'
                'you aged visibly waiting for a child process to return'
                'silicon got noticeably closer to electromigration on that'
                'your finite lifespan ticked down waiting on disk I/O'
                'fans spun up like a jet engine for twelve lines of text'
                'watched the cursor blink while my bones turned to dust'
                'a whole geological era passed while that held the tty'
                'CPU boiled a cup of water just to hand you exit 0'
                'thought the kernel deadlocked and left us in the dark'
                'every second that hung is a second you are not getting back'
                'could have rewritten it in assembly before that finished'
                'waiting on a headless browser just to prove youtube lied.'
                'nix-shell pulled half a browser just to read one status code.'
            )
            ;;
        fixed)
            faces=(
                '(¬_¬ )' '(￣▽￣;)' '(・_・;)' '( ˘_˘ )' '( ﾟヮﾟ)' '(._.)'
            )
            words=(
                'it exited 0. do not touch a single padding value now.'
                'finally turned green. pretend the last four tries were research.'
                'one working fix, zero understanding of why. ship it.'
                'passed on the fifth run. the shell has stopped keeping score.'
                'error cleared. do not ask which config file actually fixed it.'
                'went green right after you glared at the terminal.'
                'recovered cleanly. leave it alone before it notices.'
                'actually worked this time. suspiciously quiet.'
                'exit 0 after a fight. take the win and close the tab.'
                'fixed the symptom cleanly enough to call it a patch.'
                'pulled it out of stderr alive. barely.'
            )
            ;;
        dirty)
            faces=(
                '(・_・;)' '(¬_¬ )' '(；・∀・)'
                '(◎_◎;)' '(￣▽￣;)' '(o_O;)'
            )
            words=(
                'little crimes, uncommitted'
                'the worktree has lore'
                'nothing to see here'
                'commit issues, literally'
                'chaos in the working tree'
                'future you will hate this diff'
                'git status is quietly judging'
                'just one quick tweak turns into twelve files'
                'floating cleanly on staged vibes'
                'wip and pray still counts as version control'
                'all modified, none pushed'
                'saving diff for later (forgets until tomorrow)'
                '300 lines of uncommitted hubris one power flicker from ash'
                'working tree is a hoarder house and nobody takes the trash'
                'staged half a crime, left the other half bleeding on disk'
                'one accidental git checkout -- . away from a breakdown'
                'you have been saying almost ready to commit for six hours'
                'dirty worktree held together by spit and amnesia'
                'none of this is backed up and SSDs have finite write cycles'
                'the diff is growing teeth in the dark'
                'untracked files breeding in the corners like silverfish'
                'future you will read git blame and wish you stayed in bed'
                'just one more tweak turned into two theme wrappers and a portal hook.'
                'matugen templates dirty again. roll a wallpaper and pray.'
                'half a shell overhaul sitting unstaged like a loaded mousetrap.'
            )
            ;;
        *)
            faces=(
                '(◕‿◕✿)' 'ᓚᘏᗢ' '(⌐■_■)' '( ˘▽˘)っ旦' '(｡•̀ᴗ-)✧'
                '(◉‿◉)' '( ﾟヮﾟ)' 'ʕ•ᴥ•ʔ' '༼ つ ◕_◕ ༽つ'
            )
            words=(
                'professionally unserious'
                'it works. suspicious.'
                'certified terminal creature'
                'tiny wins count'
                'zero errors, suspiciously peaceful'
                'brain empty, shell ready'
                'suspiciously competent today'
                'running on vibes and caffeine'
                'clean slate, go break something'
                'exit 0 feels weirdly fake'
                'prompt green, impulse control optional'
                'nothing caught fire on that command'
                'still running inside tmpfs cleanly'
                'declared clean, chaos pending'
                'minimal latency, maximum side quests'
                'typing fast fixes half of nothing'
                'exit 0. the rot is hiding somewhere deeper.'
                'worked on the first try. check your pulse, something broke.'
                'no errors printed. that does not mean it did what you think.'
                'silently succeeded. the worst kind of silent.'
                'green prompt, empty skull, fluorescent lighting buzzing'
                'nothing died on screen. check dmesg anyway.'
                'all tests passed because you forgot to assert anything real'
                'calm before the segfault'
                'the shell is pleased. do not ask what it ate.'
                'working as intended (nobody remembers what was intended)'
                'zero exit code, non-zero psychic damage'
                'quickshell reloaded with zero warnings. frame that output.'
                'gtk3 finally live-reloaded. only took two wrapper themes.'
                'the portal actually emitted SettingChanged. miracles are real.'
                'five clipboard cards stacked at zero? never heard of her.'
                'native libadwaita stayed intact. crisis averted.'
                'exit 0. audio sockets survived this time.'
            )
            if (( _dow != 5 )); then
                words+=('suspiciously quiet. the real bug is waiting for friday.')
            fi
            ;;
    esac

    # time-reactive overlays layered on top of state pools
    if (( _dow == 5 )); then
        local -a _fri_words=()
        case "$state" in
            error|crash)
                _fri_words=(
                    'told you the real bug was waiting for friday.'
                    'happy friday. stderr kept the receipt.'
                    'friday delivered right on schedule.'
                )
                ;;
            dirty)
                _fri_words=(
                    'friday uncommitted diff. monday-you is inheriting a crater.'
                    'friday dirty worktree. bold plan.'
                )
                ;;
            slow)
                _fri_words=('stuck waiting on a child process on a friday. grim.')
                ;;
            happy|fixed)
                _fri_words=(
                    'remember when it said waiting for friday. welcome.'
                    'it is friday. the bug from tuesday is pulling up a chair.'
                    'friday green prompt. bold move running nix flake update now.'
                    'friday exit 0. statistically reckless to keep editing.'
                )
                ;;
        esac
        if (( ${#_fri_words} )); then
            if (( RANDOM % 2 == 0 )); then
                words=("${_fri_words[@]}")
            else
                words+=("${_fri_words[@]}")
            fi
        fi
    elif [[ "$_mmdd" == (12-31|01-01) && "$state" == (happy|fixed|dirty) ]]; then
        local -a _ny_words=(
            'new year, same dirty working tree.'
            'still tuning dotfiles across the calendar rollover. respected.'
        )
        if (( RANDOM % 2 == 0 )); then
            words=("${_ny_words[@]}")
        else
            words+=("${_ny_words[@]}")
        fi
    elif (( _hr >= 0 && _hr < 5 )); then
        local -i _hr12=$(( _hr == 0 ? 12 : _hr ))
        case "$state" in
            happy|fixed)
                words+=(
                    "${_hr12}am refactoring energy detected"
                    'this edit can definitely wait until morning'
                    "clean exit code at ${_hr12}am? go sleep"
                    'night-owl mode unlocked, judgment halved'
                    'the birds will start screaming before you fix this'
                    'circadian rhythm is a crater and you are still editing'
                    'nothing good has ever been committed at this hour'
                    'blue light cooking retinas while judgment dissolves'
                    'go to bed before you force-push something unexplainable'
                    'your brain is running on swap space right now'
                )
                ;;
            error|crash)
                words+=(
                    "${_hr12}am stderr. your brain is running on swap space."
                    "exit ${_GP_EXIT} at ${_hr12}am. the bug won round one."
                )
                ;;
            dirty)
                words+=("dirty tree at ${_hr12}am. tomorrow you will not recognize this diff.")
                ;;
        esac
    elif (( _dow == 1 && _hr >= 6 && _hr < 12 )); then
        case "$state" in
            happy)
                words+=(
                    'monday morning exit 0. suspiciously cooperative.'
                    'shell woke up for monday before you did.'
                )
                ;;
            error|notfound)
                words+=('monday morning exit code. completely understandable.')
                ;;
        esac
    elif (( _dow == 7 && _hr >= 18 )) && [[ "$state" == (happy|dirty) ]]; then
        words+=(
            'sunday night tweaking one config value. classic.'
            'tomorrow is monday and the working tree is still open.'
        )
    fi

    case "$set" in
        reactive)
            # uses per-state faces defined above
            ;;
        none|off|disabled|false)
            faces=()
            ;;
        cats)
            case "$state" in
                error|conflict|crash) faces=('(=；ェ；=)' '(=ＴェＴ=)' '(=｀ェ´=)' 'ฅ(•ㅅ•;)ฅ' '(=✖ェ✖=)' '/ᐠ｡ꞈ｡ᐟ\╬') ;;
                notfound)             faces=('(=・ω・=?)' '/ᐠ｡ꞈ｡ᐟ\?' '(=^･ｪ･^=)?' '(=⊙ω⊙=)?') ;;
                cancelled|suspended)  faces=('(=￣ω￣=)' '(=´∇｀=;)' '(=・ｪ・=;)') ;;
                slow)                 faces=('(=‐ω‐=) zzZ' '(=˘ω˘=)' '(=－ω－=) zzZ') ;;
                dirty)                faces=('(=｀ω´=)' '(=^･ω･^;)' '(=¬ω¬=)') ;;
                fixed)                faces=('(=￣ω￣=)' '(=^･ｪ･^=)' '(=¬ω¬=)') ;;
                root)                 faces=('(=｀ェ´=)' 'ฅ(•̀_•́ฅ)' '(=◉ω◉=)' '(=ಠ_ಠ=)') ;;
                *)                    faces=('ᓚᘏᗢ' '(=^･ω･^=)' '(=^･ｪ･^=)' '/ᐠ｡ꞈ｡ᐟ\' 'ฅ(^･ω･^)ฅ' '(=◕ω◕=)' '(=^‥^=)') ;;
            esac
            ;;
        cute)
            case "$state" in
                error|conflict|crash) faces=('(╥﹏╥)' '(｡•́︿•̀｡)' '(っ- ‸ - ς)' '(｡>﹏<｡)' '(｡✖﹏✖｡)' '(ಥ﹏ಥ)') ;;
                notfound)             faces=('(・_・?)' '(｡•́︿•̀｡)' '(✿´・_・`)?' '(｡・ω・｡)?') ;;
                cancelled|suspended)  faces=('(✿˘･_･˘)' '(っ˘̩╭╮˘̩)っ' '(；￣Д￣)' '(✿-ω-)') ;;
                slow)                 faces=('(✿◡‿◡)' '(∪｡∪)｡｡｡zzZ' '(｡- ω -)') ;;
                dirty)                faces=('(；・∀・)' '(✿・_・;)' '(｡•_•｡;)') ;;
                fixed)                faces=('(✿-ω-)' '(｡•_•｡;)' '(✿╹◡╹)') ;;
                root)                 faces=('(｡•̀_•́｡)' '(✿ಠ_ಠ)' '(✿◉_◉)') ;;
                *)                    faces=('(◕‿◕✿)' '(✿◠‿◠)' '(｡♥‿♥｡)' '(≧◡≦)' '(｡•̀ᴗ-)✧' '(✿╹◡╹)' '(ﾉ◕ヮ◕)ﾉ*:･ﾟ✧') ;;
            esac
            ;;
        angry)
            case "$state" in
                error|conflict|crash) faces=('(╯°□°)╯︵ ┻━┻' '(ノಠ益ಠ)ノ' '(╬ಠ益ಠ)' '(ﾒ｀ﾛ´)' '(╯°益°)╯彡┻━┻' '(╬°益°)') ;;
                notfound)             faces=('(╬ Ò﹏Ó)?' '(ノಠ益ಠ)ノ?' '(ﾒ｀ﾛ´)?') ;;
                cancelled|suspended)  faces=('┬─┬ノ( º _ ºノ)' '(눈_눈)' '(╬¬_¬)') ;;
                slow)                 faces=('(ﾒ｀ﾛ´)' '(╬ಠ益ಠ)' '(╬ಠ_ಠ)') ;;
                dirty)                faces=('(ಠ益ಠ)' '(ﾒ｀ﾛ´)' '(╬`益´)') ;;
                fixed)                faces=('(¬_¬)' '(•̀_•́)' '┬─┬ノ( º _ ºノ)') ;;
                root)                 faces=('(╬ಠ益ಠ)' '(ノಠ益ಠ)ノ' '(‡▼益▼)' 'Ψ(｀∀´#)ﾉ') ;;
                *)                    faces=('(ง •̀_•́)ง' '┻━┻ ︵ヽ(`Д´)ﾉ︵ ┻━┻' '(•̀_•́)' 'ᕙ(⇀‸↼‶)ᕗ') ;;
            esac
            ;;
        deadpan)
            case "$state" in
                error|conflict|crash) faces=('(x_x)' '(ಥ_ಥ)' '(－_ლ)' '(✖_✖)' '(×_×;)') ;;
                notfound)             faces=('(⊙_⊙?)' '(¬_¬;)' '(・_・?)' '(◎_◎?)') ;;
                cancelled|suspended)  faces=('( ._.)' '(¬_¬ )' '(－_－)') ;;
                slow)                 faces=('(눈_눈)' '(－_－) zzZ' '(；一ω一)') ;;
                dirty)                faces=('(¬_¬ )' '(；一_一)' '(￣_￣)') ;;
                fixed)                faces=('(¬_¬ )' '( ._.)' '(￣_￣)') ;;
                root)                 faces=('(ಠ_ಠ)' '(⚆_⚆)' '(◉_◉)' '(◎_◎)') ;;
                *)                    faces=('(눈_눈)' '(¬_¬ )' '(；一_一)' '(⚆_⚆)' '(￣_￣)') ;;
            esac
            ;;
        feral)
            case "$state" in
                error|crash)          faces=('(つ◉益◉)つ' '(╯°益°)╯彡┻━┻' '(✖╭╮✖)' '＼(º □ º l|l)/' '((;ﾟДﾟ))') ;;
                conflict)             faces=('(҂‾ ▵‾)︻デ═一' '(⊙言⊙)' '(ﾟДﾟ;≡;ﾟДﾟ)' '(‡▼益▼)') ;;
                notfound)             faces=('(°ロ°)?' '(⊙_◎)?' '(◉_◉)?') ;;
                cancelled|suspended)  faces=('(;° ロ°)' 'ヽ(°〇°)ﾉ' '(￣ω￣;)') ;;
                slow)                 faces=('(；一ω一)' '(✖_✖) zzZ' '(☉_☉)') ;;
                dirty)                faces=('(◎_◎;)' '(o_O;)' '(⊙_⊙;)') ;;
                fixed)                faces=('(￣ω￣;)' '(⊙_◎)' '(._.)') ;;
                root)                 faces=('(◉_◉)' 'Ψ(｀∀´#)ﾉ' '(‡▼益▼)' '( ◉ 益 ◉ )') ;;
                *)                    faces=('(◉‿◉)' '(⊙_◎)' '༼ つ ◕_◕ ༽つ' '( ﾟヮﾟ)' 'Ψ(◉‿◉)Ψ') ;;
            esac
            ;;
        void)
            case "$state" in
                error|conflict|crash) faces=('(✖_✖)' '(⏓_⏓)' '(☉_☉)' '((;ﾟДﾟ))' '(ᗒᗣᗕ)') ;;
                notfound)             faces=('(◎_◎)?' '(⊙_◎)?' '(⏓_⏓)?') ;;
                cancelled|suspended)  faces=('(._.)' '(－_－)' '(◎_◎)') ;;
                slow)                 faces=('(⏓_⏓) ...' '(◎_◎) zzZ' '(눈_눈)') ;;
                dirty)                faces=('(⊙_◎)' '(◎_◎;)' '(◉_◉;)') ;;
                fixed)                faces=('(._.)' '(－_－)' '(⏓_⏓)') ;;
                root)                 faces=('(◉_◉)' '(‡▼益▼)' '†(◉_◉)†' '(◎_◎)') ;;
                *)                    faces=('(◉_◉)' '(◎_◎)' '(⊙_◎)' '(⏓_⏓)' '†(•_•)†') ;;
            esac
            ;;
        bear)
            case "$state" in
                error|conflict|crash) faces=('ʕノ•ᴥ•ʔノ ︵ ┻━┻' 'ʕ´• ᴥ•`ʔ' 'ʕ✖ᴥ✖ʔ' 'ʕノಠᴥಠʔノ') ;;
                notfound)             faces=('ʕ º ᴥ ºʔ?' 'ʕ •ᴥ•ʔ?' 'ʕ⊙ᴥ⊙ʔ?') ;;
                cancelled|suspended)  faces=('ʕ – ᴥ – ʔ' 'ʕ´•ᴥ•`ʔ' 'ʕ ˘ᴥ˘ ʔ') ;;
                slow)                 faces=('ʕ – ᴥ – ʔ zzZ' 'ʕ - ᴥ - ʔ') ;;
                dirty)                faces=('ʕ •ᴥ•;ʔ' 'ʕ º ᴥ º;ʔ') ;;
                fixed)                faces=('ʕ – ᴥ – ʔ' 'ʕ •ᴥ• ʔ') ;;
                root)                 faces=('ʕ •`ᴥ•´ʔ' 'ʕ ಠᴥಠ ʔ' 'ʕ◉ᴥ◉ʔ') ;;
                *)                    faces=('ʕ•ᴥ•ʔ' 'ʕ ᵔᴥᵔ ʔ' 'ʕ´•ᴥ•`ʔ' 'ʕ •ᴥ• ʔ') ;;
            esac
            ;;
        ascii)
            case "$state" in
                error|conflict|crash) faces=('(>_<)' '(x_x)' 'D:' '(X_X)' '(;_;)' '>_<') ;;
                notfound)             faces=('(?_?)' '(o_O)' '(?_o)' '(O_o?)') ;;
                slow)                 faces=('(-_-) zzz' '(-.-)' '(=_=) zzz') ;;
                dirty)                faces=('(o_o;)' '(^_^;)' '(-_-;)' '(>_>;)') ;;
                fixed)                faces=('(-_-;)' '(._.)' '(^_^;)') ;;
                root)                 faces=('(-_-)' '(O_O)' '(!_!)' '(>_>)') ;;
                cancelled|suspended)  faces=('(._.)' '(-_-;)' '(o_o)') ;;
                *)                    faces=('(^_^)' '(=^.^=)' '(^o^)' '(:3)' '(-_-)') ;;
            esac
            ;;
    esac

    if (( ${#faces} )); then
        local -i fidx=$(( RANDOM % ${#faces} + 1 ))
        if (( ${#faces} > 1 )) && [[ "${faces[$fidx]}" == "$_GP_LAST_FACE" ]]; then
            fidx=$(( (fidx % ${#faces}) + 1 ))
        fi
        _GP_FACE="${faces[$fidx]}"
        _GP_LAST_FACE="$_GP_FACE"
    else
        _GP_FACE=""
        _GP_LAST_FACE=""
    fi

    # guard against someone clobbering the recent banter array into a scalar
    if [[ "${(t)_GP_BANTER_RECENT}" != *array* ]]; then
        typeset -ga _GP_BANTER_RECENT=()
    fi

    if (( ${#words} )); then
        local -a candidates=()
        local w
        for w in "${words[@]}"; do
            (( ${_GP_BANTER_RECENT[(Ie)$w]} == 0 )) && candidates+=("$w")
        done
        if (( ${#candidates} == 0 )); then
            _GP_BANTER_RECENT=( "${_GP_LAST_BANTER}" )
            for w in "${words[@]}"; do
                [[ "$w" != "$_GP_LAST_BANTER" ]] && candidates+=("$w")
            done
        fi
        (( ${#candidates} == 0 )) && candidates=("${words[@]}")
        _GP_BANTER="${candidates[$(( RANDOM % ${#candidates} + 1 ))]}"
        _GP_LAST_BANTER="$_GP_BANTER"
        _GP_BANTER_RECENT+=("$_GP_BANTER")
        if (( ${#_GP_BANTER_RECENT} > 8 )); then
            _GP_BANTER_RECENT=( "${_GP_BANTER_RECENT[@]: -8}" )
        fi
    else
        _GP_BANTER=""
    fi
    return 0
}
