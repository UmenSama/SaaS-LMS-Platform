import React from 'react'
import CompanionCard from '../components/CompanionCard';
import CompanionsList from '@/components/CompanionsList';
import Cta from '@/components/Cta';
import { auth } from '@clerk/nextjs/server';
import { getAllCompanions, getUserSessions } from '@/lib/actions/companion.actions';
import { cn, getSubjectColor } from '@/lib/utils';

const Page = async () => {

  const companions = await getAllCompanions({limit:3});
  // Sessions are private (RLS), so only show the signed-in user's own history.
  const { userId } = await auth();
  const recentSessionsCompanions = userId ? await getUserSessions(userId, 10) : [];

  return (
    <main>
      <h1>Popular Companions</h1>

      <section className = "home-section">
        {companions.map((companion)=>(
            <CompanionCard //this is passed as props to the CompanionCard component
              key={companion.id}
              {...companion}
              color={getSubjectColor(companion.subject)}
            />
        ))}
        

      </section>
      
     <section className={cn("home-section", !userId && "justify-center")}>
      {userId && (
        <CompanionsList
          title="Your Recent Sessions"
          companions = {recentSessionsCompanions}
          classNames = "w-2/3 max-lg:w-full"
        />
      )}
      <Cta/>
     </section>

    </main>
  )
}

export default Page