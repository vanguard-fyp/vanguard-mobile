/// Bundled first-aid steps for offline AI Assist.
///
/// Written for lay responders following widely published first-aid guidance
/// (resuscitation-council CPR basics, Red Cross / St John first aid), with
/// Malaysian emergency numbers. Offline AI answers are grounded on these, so
/// medical steps come from written text rather than the model's memory.
/// Always paired with "call 999" — this is first aid, not medical care.
class FirstAidTopic {
  const FirstAidTopic({required this.title, required this.steps});

  final String title;
  final List<String> steps;
}

const List<FirstAidTopic> kFirstAidTopics = [
  FirstAidTopic(
    title: 'CPR for adults',
    steps: [
      'Check the area is safe, then tap the person and shout to see if they respond.',
      'If they do not respond and are not breathing normally (gasping is not normal breathing), call 999 and put the phone on speaker. Ask someone to find an AED (defibrillator).',
      'Kneel beside them. Put the heel of one hand in the centre of the chest, the other hand on top, arms straight.',
      'Push hard and fast: about 5 to 6 cm deep, 100 to 120 times a minute, letting the chest come fully back up after each push.',
      'If you are trained, give 2 rescue breaths after every 30 compressions. If not, keep doing chest compressions without stopping.',
      'Turn on the AED as soon as it arrives and follow its voice instructions.',
      'Keep going until help arrives, the person starts breathing normally, or you are too exhausted to continue.',
    ],
  ),
  FirstAidTopic(
    title: 'CPR for children and babies',
    steps: [
      'Call 999 and put the phone on speaker. If the child is not breathing normally, start CPR straight away.',
      'Open the airway by gently tilting the head back and lifting the chin, then give 5 rescue breaths. For a baby, cover the mouth and nose with your mouth.',
      'Child (over 1 year): push on the centre of the chest with one or two hands, about one third of the chest depth (about 5 cm).',
      'Baby (under 1 year): push on the centre of the chest just below the nipple line with two fingers, about 4 cm deep.',
      'Give 30 compressions at 100 to 120 a minute, then 2 rescue breaths, and repeat.',
      'Use an AED as soon as one is available. Continue until help arrives or the child breathes normally.',
    ],
  ),
  FirstAidTopic(
    title: 'Choking',
    steps: [
      'If the person can cough, speak or breathe, encourage them to keep coughing.',
      'If they cannot cough, speak or breathe: lean them forward and give up to 5 firm back blows between the shoulder blades with the heel of your hand.',
      'If that fails, give up to 5 abdominal thrusts: stand behind them, put a fist just above the belly button, grab it with your other hand and pull sharply inwards and upwards.',
      'Keep alternating 5 back blows and 5 abdominal thrusts. Call 999 if the blockage does not clear.',
      'For a pregnant or very large person, give chest thrusts instead of abdominal thrusts.',
      'Baby under 1 year: lay them face down along your forearm supporting the head, give 5 back blows, then turn them over and give 5 chest thrusts with two fingers. Never give abdominal thrusts to a baby.',
      'If the person becomes unresponsive, call 999 and start CPR.',
    ],
  ),
  FirstAidTopic(
    title: 'Severe bleeding',
    steps: [
      'Call 999 for heavy bleeding.',
      'Press firmly and directly on the wound with a clean cloth or dressing, and keep pressing for at least 10 minutes.',
      'If blood soaks through, put more cloth on top and keep pressing. Do not lift the first layer.',
      'If something is stuck in the wound, do not pull it out. Press around it instead.',
      'For life-threatening bleeding from an arm or leg that pressure cannot stop, tie a tourniquet (a wide strap or belt) 5 to 7 cm above the wound, not on a joint. Tighten until the bleeding stops and note the time it was applied.',
      'Keep the person lying down and warm, and watch for signs of shock.',
    ],
  ),
  FirstAidTopic(
    title: 'Burns',
    steps: [
      'Cool the burn under cool running water for 20 minutes as soon as possible.',
      'Remove rings, watches and clothing near the burn, unless they are stuck to the skin.',
      'Cover the burn loosely with cling film or a clean, non-fluffy cloth.',
      'Do not use ice, butter, toothpaste or oil, and do not burst blisters.',
      'Get medical help for large or deep burns, burns on the face, hands or genitals, electrical or chemical burns, and burns on children.',
      'For chemical burns, brush off any powder, then rinse with running water for at least 20 minutes.',
    ],
  ),
  FirstAidTopic(
    title: 'Drowning',
    steps: [
      'Do not go into fast-moving or deep floodwater yourself. Reach with a pole or rope, or throw something that floats.',
      'Once the person is out of the water, call 999.',
      'If they are not breathing normally, give 5 rescue breaths, then start CPR with 30 compressions and 2 breaths.',
      'If they are breathing, put them in the recovery position and keep them warm.',
      'Anyone who nearly drowned should see a doctor, because breathing problems can appear hours later.',
    ],
  ),
  FirstAidTopic(
    title: 'Electric shock',
    steps: [
      'Do not touch the person until the power is switched off at the mains or the source is clear.',
      'Stay well away from fallen power lines, especially in floodwater, and report them to TNB.',
      'Once it is safe, check their breathing. If they are not breathing normally, call 999 and start CPR.',
      'Cool any burns with running water and cover them loosely.',
      'Everyone who has had an electric shock should see a doctor.',
    ],
  ),
  FirstAidTopic(
    title: 'Unconscious but breathing (recovery position)',
    steps: [
      'Call 999.',
      'Roll the person onto their side, bend the top leg so they do not roll forward, and tilt the head back slightly so the airway stays open.',
      'Keep checking their breathing. If it stops, start CPR.',
      'If you suspect a neck or back injury, keep the head and neck still unless you need to move them to keep them breathing.',
    ],
  ),
  FirstAidTopic(
    title: 'Shock',
    steps: [
      'Signs: pale, cold and clammy skin, fast breathing, weakness or confusion, often after injury or heavy bleeding.',
      'Call 999 and treat any cause you can, such as bleeding.',
      'Lay the person down and raise their legs if this does not hurt them.',
      'Keep them warm with a blanket and give nothing to eat or drink.',
      'Stay with them and keep checking their breathing.',
    ],
  ),
  FirstAidTopic(
    title: 'Broken bones and sprains',
    steps: [
      'Do not try to straighten the limb. Keep it still in the position you found it.',
      'Support it with padding, or a splint made from a rolled newspaper or board tied above and below the injury.',
      'Cover any open wound with a clean dressing.',
      'Apply a cold pack wrapped in cloth for up to 20 minutes to reduce swelling.',
      'Get medical help. Call 999 for a broken thigh, hip, neck or back, or if the limb is cold, pale or numb.',
    ],
  ),
  FirstAidTopic(
    title: 'Head injury',
    steps: [
      'Call 999 if the person was knocked out, is confused or drowsy, vomits repeatedly, has a seizure, has clear fluid from the nose or ears, or has a worsening headache.',
      'Keep them still and calm. Hold a cold compress on the bump.',
      'If you suspect a neck injury, do not move their head.',
      'Watch them closely for 24 hours for any change in alertness.',
    ],
  ),
  FirstAidTopic(
    title: 'Snake bite',
    steps: [
      'Move away from the snake. Do not try to catch or kill it; a photo from a safe distance helps doctors.',
      'Keep the person calm and still, and keep the bitten limb still and at rest.',
      'Remove rings, watches and tight clothing near the bite before it swells.',
      'Do not cut the bite, suck out venom, apply ice or tie a tight tourniquet.',
      'Call 999 and get to a hospital as quickly as possible, even if they feel fine.',
    ],
  ),
  FirstAidTopic(
    title: 'Heat stroke',
    steps: [
      'Signs: very hot skin, confusion, headache, fainting or collapse after heat exposure.',
      'Call 999 and move the person into shade or a cool place.',
      'Cool them quickly: wet the skin with cool water and fan them, and put cold packs on the neck, armpits and groin.',
      'Give small sips of water only if they are fully awake.',
      'If they become unresponsive and stop breathing normally, start CPR.',
    ],
  ),
  FirstAidTopic(
    title: 'Hypothermia after floodwater or rain',
    steps: [
      'Signs: shivering, cold pale skin, slurred speech, clumsiness or confusion after being wet and cold for a long time.',
      'Move the person somewhere dry and sheltered, and remove wet clothing.',
      'Wrap them in dry blankets or clothing, including the head.',
      'Give warm sweet drinks if they are fully awake. No alcohol.',
      'Handle them gently and do not rub their arms or legs. Call 999 if they are drowsy or confused.',
    ],
  ),
  FirstAidTopic(
    title: 'Floodwater wounds and leptospirosis',
    steps: [
      'Wash any cut or wound that touched floodwater with clean water and soap, then cover it with a waterproof dressing.',
      'Avoid wading through floodwater with open wounds, and wear boots and gloves when cleaning up.',
      'See a doctor if a wound becomes red, swollen, hot or painful.',
      'Fever, headache, muscle pain (especially in the calves) or red eyes from 2 days to 4 weeks after floodwater contact can mean leptospirosis (kencing tikus). See a doctor and say you were in floodwater.',
      'Drink only boiled or bottled water. For diarrhoea, drink oral rehydration salts and get help if it does not stop.',
    ],
  ),
  FirstAidTopic(
    title: 'Breathing difficulty and asthma (haze or smoke)',
    steps: [
      'Sit the person upright, keep them calm and move them indoors away from smoke or haze, with windows closed.',
      'If they have a reliever inhaler (usually blue), help them use it as their doctor prescribed.',
      'Call 999 if they struggle to speak, their lips turn blue, or the inhaler does not help within a few minutes.',
      'If they become unresponsive and stop breathing normally, start CPR.',
    ],
  ),
  FirstAidTopic(
    title: 'Stroke',
    steps: [
      'Use FAST. Face: is one side drooping? Arms: can they raise both arms? Speech: is it slurred or strange? Time: call 999 straight away.',
      'Note the time the symptoms started and tell the ambulance crew.',
      'Keep them comfortable and give nothing to eat or drink.',
      'If they become unresponsive but are breathing, put them in the recovery position.',
    ],
  ),
  FirstAidTopic(
    title: 'Heart attack',
    steps: [
      'Signs: chest pain or pressure that may spread to the arm, neck, jaw or back, with sweating, breathlessness or nausea.',
      'Call 999 straight away.',
      'Sit them down, rest and keep them calm.',
      'If they are awake and not allergic to aspirin, let them slowly chew one adult aspirin (300 mg).',
      'If they become unresponsive and stop breathing normally, start CPR and use an AED if available.',
    ],
  ),
  FirstAidTopic(
    title: 'Seizure (fit)',
    steps: [
      'Move dangerous objects away and cushion their head. Do not hold them down.',
      'Do not put anything in their mouth.',
      'Time the seizure. Call 999 if it lasts more than 5 minutes, they have another one, they are injured, it happened in water, or it is their first seizure.',
      'When the jerking stops, put them in the recovery position and stay with them until they are fully awake.',
    ],
  ),
];

/// Malaysian emergency numbers, given to the offline assistant verbatim so it
/// never has to recall (or invent) one.
const List<({String service, String number})> kEmergencyNumbers = [
  (service: 'Police and ambulance (MERS 999)', number: '999'),
  (service: 'Emergency from any mobile phone', number: '112'),
  (service: 'Fire and Rescue (Bomba)', number: '994'),
  (service: 'Civil Defence (APM)', number: '991'),
];
