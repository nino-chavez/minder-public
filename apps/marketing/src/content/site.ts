export const launchStatus = {
  label: 'On the App Store',
  detail: 'Minder: Your Day is free on the App Store for iPhone and iPad running iOS 17 or later.',
  appStoreUrl: 'https://apps.apple.com/us/app/minder-your-day/id6803974428',
} as const;

export const features = [
  {
    title: 'One clear view of the day',
    body: 'See what is happening now, what comes next, and the activities and tasks still ahead.',
  },
  {
    title: 'Activities and tasks belong in Minder',
    body: 'Choose Activity or Task. Give an activity a time, mark it all day, or leave it unscheduled. Tasks are things to finish, without a date or time.',
  },
  {
    title: 'Your calendars stay read-only',
    body: 'See events from the calendars you choose alongside your Minder plans. Calendar events stay unchanged.',
  },
  {
    title: 'Review before anything is saved',
    body: 'Paste text, choose a text file, or share information from another app. Check the draft and fill in missing details before saving.',
  },
  {
    title: 'The details travel with the activity',
    body: 'Keep people, locations, notes, things to bring, reminders, and reusable routines close to the plan they support.',
  },
  {
    title: 'The next action can reach the Home Screen',
    body: 'An optional widget shows Right Now or Up Next while keeping private notes, people, and addresses out of view.',
  },
] as const;

export const walkthroughs = [
  {
    number: '01',
    title: 'Add what is happening',
    body: 'Choose Activity for a plan or Task for something to finish. Set an activity’s timing when you know it.',
  },
  {
    number: '02',
    title: 'Check the details',
    body: 'Check the title, date, time, place, people, and notes. Fill in anything missing that you need.',
  },
  {
    number: '03',
    title: 'Run the day from Today',
    body: 'See what is happening now, what comes next, and what still needs attention without changing Calendar.',
  },
  {
    number: '04',
    title: 'Correct without fear',
    body: 'Edit Minder details, hide noise for today, or undo a reversible change when the day shifts.',
  },
] as const;

export const demos = [
  {
    title: 'Run a mixed day',
    body: 'See a featured activity, what comes next, and tasks in Later. Filter the example day by person.',
    href: '/demo/#today',
  },
  {
    title: 'Review before saving',
    body: 'Choose a type and timing, check the details, and confirm a sample draft.',
    href: '/demo/#review',
  },
  {
    title: 'Reuse the preparation',
    body: 'Apply a preparation list to an activity, then try Undo.',
    href: '/demo/#routines',
  },
] as const;
