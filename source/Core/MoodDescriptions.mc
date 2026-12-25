// GENERATED FILE - do not edit by hand.
// Source: content/mood_descriptions.json
// Regenerate: python scripts/build_descriptions.py
// Only entries with approved=true are compiled into the app.

import Toybox.Lang;

module CoreMoodDescriptions {
    const MOOD_COUNT = 4;

    const EMPHASIS_STRESS = 0;
    const EMPHASIS_ENERGY = 1;
    const EMPHASIS_BOTH = 2;
    const EMPHASIS_NEUTRAL = 3;
    const EMPHASIS_LEARNING = 4;

    const DIRECTION_DOWN = 0;
    const DIRECTION_UP = 1;
    const DIRECTION_ANY = 2;

    const TEXTS = [
        [
            "You're {stressDropPct}% more relaxed than usual for {timeOfDay} — enjoy it!",
            "{stressDropPct}% less tension than your {timeOfDay} norm. Nice work!",
            "Stress is {stressDropPct}% below your {timeOfDay} baseline. Enjoy the calm!",
            "Calmer than most {timeOfDay}s by {stressDropPct}%. You've earned this!",
            "Battery is {bbDropPct}% below your {timeOfDay} baseline — recharge time!",
            "{bbDropPct}% lower charge than usual for {timeOfDay}. Rest up!",
            "Running {bbDropPct}% under your {timeOfDay} energy. Refuel and reset!",
            "Low battery for this hour: {bbDropPct}% below baseline. Take the hint!",
            "Calm, low battery: stress {stressDropPct}% down, battery {bbDropPct}% down. Rest well!",
            "Stress {stressDropPct}% down, battery {bbDropPct}% down. A low-power hour — rest well!",
            "A calm read for your {timeOfDay}. Nothing to fix — nice!",
            "Well done staying calm this {timeOfDay}. Keep that streak alive!",
            "A steady, restful {timeOfDay}. Rest is productive — own it!",
            "Still learning your {timeOfDay} rhythm. Rest when you can — you've got this!"
        ],
        [
            "You're {stressDropPct}% calmer than your usual {timeOfDay}. Use that edge!",
            "{stressDropPct}% less stress than your {timeOfDay} norm. Go make it count!",
            "Stress is {stressDropPct}% below baseline for {timeOfDay}. Prime time — go!",
            "Calmer by {stressDropPct}% this {timeOfDay}. Take the win and run with it!",
            "Battery is {bbRisePct}% above your {timeOfDay} baseline. You're charged up!",
            "{bbRisePct}% more charge than usual for {timeOfDay}. Put it to work!",
            "Battery is {bbRisePct}% above your {timeOfDay} baseline. Make it count!",
            "Charged {bbRisePct}% above your {timeOfDay} norm. Go get it!",
            "Calm and charged: stress {stressDropPct}% down, battery {bbRisePct}% up. Ride it!",
            "{stressDropPct}% less stress, {bbRisePct}% more battery than usual. Own the day!",
            "A steady, capable read for your {timeOfDay}. You're ready!",
            "A calm, charged {timeOfDay}. Well done — now go do something great!",
            "Your {timeOfDay} looks balanced. Ready when you are — let's go!",
            "Still learning your {timeOfDay} rhythm. Good window — make the most of it!"
        ],
        [
            "Stress is {stressRisePct}% above your usual {timeOfDay}. Ease off — you've got this!",
            "{stressRisePct}% more tension than your {timeOfDay} norm. Breathe — one thing at a time!",
            "You're {stressRisePct}% above baseline stress for {timeOfDay}. Slow down and reset!",
            "Stress is running {stressRisePct}% high for this hour. Protect your energy!",
            "Battery is {bbDropPct}% below your {timeOfDay} baseline. Recharge — you've earned it!",
            "{bbDropPct}% lower charge than usual for {timeOfDay}. Rest is a power move!",
            "Running {bbDropPct}% under your {timeOfDay} energy. Refuel — future you says thanks!",
            "Low battery for this hour: {bbDropPct}% below baseline. Take five — seriously!",
            "Stress {stressRisePct}% up, battery {bbDropPct}% down this {timeOfDay}. Be gentle!",
            "Heavy load: {stressRisePct}% more stress, {bbDropPct}% less charge. One step at a time!",
            "A harder-than-usual {timeOfDay}. Go gently — small steps still count!",
            "You're carrying a lot this {timeOfDay}. Be kind to yourself — you're doing enough!",
            "This {timeOfDay} is asking a lot. Breathe — you don't have to do it all!",
            "Still learning your {timeOfDay} rhythm. Take the pressure off — rest is data too!"
        ],
        [
            "Stress is {stressRisePct}% above your usual {timeOfDay}. Channel it — you've got fuel!",
            "{stressRisePct}% more tension than your {timeOfDay} norm. Aim it at one thing!",
            "You're {stressRisePct}% above baseline stress for {timeOfDay}. Turn it into drive!",
            "Stress is running {stressRisePct}% high this hour. Use the edge — don't let it use you!",
            "Battery is {bbRisePct}% above your {timeOfDay} baseline. Ride the wave!",
            "{bbRisePct}% more charge than usual for {timeOfDay}. Go make something happen!",
            "Battery is {bbRisePct}% above your {timeOfDay} baseline. Point it at what matters!",
            "Charged {bbRisePct}% above your {timeOfDay} norm. Big energy — aim it well!",
            "Charged and switched on: stress {stressRisePct}% up, battery {bbRisePct}% up. Go!",
            "{stressRisePct}% more stress, {bbRisePct}% more battery than usual. Channel the buzz!",
            "A lively read for your {timeOfDay}. Channel it — you're on!",
            "Lots of energy this {timeOfDay}. Point it at one thing and go!",
            "A switched-on {timeOfDay}. Aim it well — momentum is yours!",
            "Still learning your {timeOfDay} rhythm. Ride the energy — you're warming up!"
        ]
    ];

    const SHORTS = [
        [
            "{stressDropPct}% more relaxed — enjoy!",
            "{stressDropPct}% less tension. Nice!",
            "{stressDropPct}% calmer — enjoy the calm!",
            "{stressDropPct}% calmer — you earned it!",
            "{bbDropPct}% low — recharge time!",
            "{bbDropPct}% low — rest up!",
            "{bbDropPct}% low — refuel and reset!",
            "{bbDropPct}% low — take the hint!",
            "Calm, battery {bbDropPct}% low — rest!",
            "Low stress, low battery — recharge!",
            "Calm read — nothing to fix!",
            "Calm streak — keep it alive!",
            "Restful hour — own it!",
            "Learning your rhythm — rest up!"
        ],
        [
            "{stressDropPct}% calmer — use that edge!",
            "{stressDropPct}% less stress — go!",
            "{stressDropPct}% calmer — prime time!",
            "{stressDropPct}% calmer — run with it!",
            "{bbRisePct}% charged — go!",
            "{bbRisePct}% more charge — use it!",
            "{bbRisePct}% more charge — make it count!",
            "{bbRisePct}% charged — go get it!",
            "Calm and charged — ride it!",
            "Less stress, more charge — own it!",
            "Steady and ready — go!",
            "Calm and charged — well done!",
            "Balanced — ready when you are!",
            "Learning your rhythm — go for it!"
        ],
        [
            "{stressRisePct}% high — ease off!",
            "{stressRisePct}% more tension — breathe!",
            "{stressRisePct}% high — slow down!",
            "{stressRisePct}% high — protect energy!",
            "{bbDropPct}% low — recharge!",
            "{bbDropPct}% low — rest is power!",
            "{bbDropPct}% low — refuel!",
            "{bbDropPct}% low — take five!",
            "Stress up, battery down — be gentle!",
            "Heavy load — one step at a time!",
            "Harder hour — go gently!",
            "Carrying a lot — go easy on yourself!",
            "Asking a lot — breathe!",
            "Learning your rhythm — rest is data!"
        ],
        [
            "{stressRisePct}% high — channel it!",
            "{stressRisePct}% more tension — aim it!",
            "{stressRisePct}% high — make it drive!",
            "{stressRisePct}% high — use the edge!",
            "{bbRisePct}% charged — ride the wave!",
            "{bbRisePct}% more charge — go!",
            "{bbRisePct}% more charge — point it well!",
            "{bbRisePct}% charged — aim it well!",
            "Charged and switched on — go!",
            "More stress, more charge — channel it!",
            "Lively hour — you're on!",
            "Big energy — point it at one thing!",
            "Switched on — aim it well!",
            "Learning your rhythm — ride it!"
        ]
    ];

    const EMPHASIS = [
        [
            0,
            0,
            0,
            0,
            1,
            1,
            1,
            1,
            2,
            2,
            3,
            3,
            3,
            4
        ],
        [
            0,
            0,
            0,
            0,
            1,
            1,
            1,
            1,
            2,
            2,
            3,
            3,
            3,
            4
        ],
        [
            0,
            0,
            0,
            0,
            1,
            1,
            1,
            1,
            2,
            2,
            3,
            3,
            3,
            4
        ],
        [
            0,
            0,
            0,
            0,
            1,
            1,
            1,
            1,
            2,
            2,
            3,
            3,
            3,
            4
        ]
    ];

    const DIRECTION = [
        [
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            2,
            2,
            2,
            2
        ],
        [
            0,
            0,
            0,
            0,
            1,
            1,
            1,
            1,
            0,
            0,
            2,
            2,
            2,
            2
        ],
        [
            1,
            1,
            1,
            1,
            0,
            0,
            0,
            0,
            1,
            1,
            2,
            2,
            2,
            2
        ],
        [
            1,
            1,
            1,
            1,
            1,
            1,
            1,
            1,
            1,
            1,
            2,
            2,
            2,
            2
        ]
    ];

    const ENERGY_DIRECTION = [
        [
            2,
            2,
            2,
            2,
            2,
            2,
            2,
            2,
            0,
            0,
            2,
            2,
            2,
            2
        ],
        [
            2,
            2,
            2,
            2,
            2,
            2,
            2,
            2,
            1,
            1,
            2,
            2,
            2,
            2
        ],
        [
            2,
            2,
            2,
            2,
            2,
            2,
            2,
            2,
            0,
            0,
            2,
            2,
            2,
            2
        ],
        [
            2,
            2,
            2,
            2,
            2,
            2,
            2,
            2,
            1,
            1,
            2,
            2,
            2,
            2
        ]
    ];
}
