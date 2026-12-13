@IsTest(testFor='ApexClass:PW_MatchingSkillsService')
private class PW_MatchingSkillsServiceTest {
    private static final String MINIMUM = 'Minimum Access - Salesforce';

    private static User userWith(List<String> access) {
        return PW_TestDataFactory.createUser(MINIMUM, access);
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static PW_Skill__c skill(String name, String category) {
        return (PW_Skill__c) PW_TestDataFactoryPeople.skill()
            .put('Name', name)
            .put('PW_Category__c', category)
            .put('PW_Active__c', true)
            .insertOne();
    }

    private static void giveSkill(Id contactId, Id skillId, String level) {
        PW_TestDataFactoryPeople.volunteerSkill()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Volunteer_Skill__c.PW_Contact__c => contactId,
                        PW_Volunteer_Skill__c.PW_Skill__c => skillId,
                        PW_Volunteer_Skill__c.PW_Level__c => level,
                        PW_Volunteer_Skill__c.PW_Verified__c => true
                    }
                }
            );
    }

    private static void giveSlot(Id contactId, String day, Integer fromHour) {
        PW_TestDataFactoryPeople.availability()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Availability__c.PW_Contact__c => contactId,
                        PW_Availability__c.PW_Day_Of_Week__c => day,
                        PW_Availability__c.PW_Start_Time__c => Time.newInstance(fromHour, 0, 0, 0),
                        PW_Availability__c.PW_End_Time__c => Time.newInstance(fromHour + 3, 0, 0, 0)
                    }
                }
            );
    }

    private static PW_VolunteerSkillInputDto skillInput(Id skillId, String level) {
        PW_VolunteerSkillInputDto input = new PW_VolunteerSkillInputDto();
        input.skillId = skillId;
        input.level = level;
        return input;
    }

    private static PW_AvailabilitySlotDto slotInput(String day, String startTime, String endTime) {
        PW_AvailabilitySlotDto input = new PW_AvailabilitySlotDto();
        input.dayOfWeek = day;
        input.startTime = startTime;
        input.endTime = endTime;
        return input;
    }

    private static PW_SkillsAndAvailabilityDto answers(PW_VolunteerSkillInputDto skill, PW_AvailabilitySlotDto slot) {
        PW_SkillsAndAvailabilityDto value = new PW_SkillsAndAvailabilityDto();
        value.skills = skill == null
            ? new List<PW_VolunteerSkillInputDto>()
            : new List<PW_VolunteerSkillInputDto>{ skill };
        value.availability = slot == null
            ? new List<PW_AvailabilitySlotDto>()
            : new List<PW_AvailabilitySlotDto>{ slot };
        return value;
    }

    private static Contact personWhoTravels(Integer km, Id ownerId) {
        return PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{ Contact.PW_Max_Distance_Km__c => km, Contact.OwnerId => ownerId }
            }
        )[0];
    }

    private static Decimal distanceOf(Id contactId) {
        return [SELECT PW_Max_Distance_Km__c FROM Contact WHERE Id = :contactId WITH SYSTEM_MODE].PW_Max_Distance_Km__c;
    }

    private static Integer recordsOf(Id contactId) {
        return [SELECT COUNT() FROM PW_Volunteer_Skill__c WHERE PW_Contact__c = :contactId WITH SYSTEM_MODE] +
            [SELECT COUNT() FROM PW_Availability__c WHERE PW_Contact__c = :contactId WITH SYSTEM_MODE];
    }

    @IsTest
    static void listsOnlyActiveSkillsWithAllowListedFields() {
        skill('Forklift', 'Skill');
        skill('Spanish', 'Language');
        PW_TestDataFactoryPeople.skill().put('Name', 'Old Skill').put('PW_Active__c', false).insertOne();

        List<PW_SkillViewDto> skills;
        System.runAs(userWith(new List<String>())) {
            skills = new PW_MatchingSkillsService().listSkills();
        }

        Assert.areEqual(2, skills.size(), 'Only active skills');
        Assert.areEqual('Forklift', skills[0].name, 'Skills come by name');
        Assert.areEqual('Skill', skills[0].category, 'Each skill has its category');
        Assert.areEqual('Spanish', skills[1].name, 'Skills come by name');
        Assert.areEqual(
            new Set<String>{ 'skillId', 'name', 'category' },
            ((Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(skills[0]))).keySet(),
            'Each skill holds only its Id, name, and category'
        );
    }

    @IsTest
    static void listsTwoHundredSkillsInOneQuery() {
        PW_TestDataFactoryPeople.skill().put('PW_Active__c', true).insertMany(202);

        List<PW_SkillViewDto> skills;
        Integer queries;
        System.runAs(userWith(new List<String>())) {
            Test.startTest();
            skills = new PW_MatchingSkillsService().listSkills();
            queries = Limits.getQueries();
            Test.stopTest();
        }

        Assert.areEqual(202, skills.size(), 'Every active skill');
        Assert.areEqual(1, queries, 'The catalog is one query');
    }

    @IsTest
    static void givesTheSignedInVolunteerOnlyTheirOwn() {
        List<Contact> people = new List<Contact>{
            personWhoTravels(25, UserInfo.getUserId()),
            personWhoTravels(40, UserInfo.getUserId())
        };
        PW_Skill__c forklift = skill('Forklift', 'Skill');
        giveSkill(people[0].Id, forklift.Id, 'Expert');
        giveSlot(people[0].Id, 'Saturday', 8);
        giveSkill(people[1].Id, skill('Spanish', 'Language').Id, 'Beginner');
        giveSlot(people[1].Id, 'Monday', 18);

        PW_SkillsAndAvailabilityDto mine;
        Integer queries;
        System.runAs(userWith(new List<String>())) {
            Test.startTest();
            mine = new PW_MatchingSkillsService().getMySkillsAndAvailability(signedIn(people[0].Id));
            queries = Limits.getQueries();
            Test.stopTest();
        }

        Assert.isTrue(queries <= 3, 'Within 3 queries, used ' + queries);
        Assert.areEqual(1, mine.skills.size(), 'Only Ava\'s skill');
        Assert.areEqual(forklift.Id, mine.skills[0].skillId, 'Ava has Forklift');
        Assert.areEqual('Expert', mine.skills[0].level, 'At her level');
        Assert.areEqual(1, mine.availability.size(), 'Only Ava\'s availability');
        Assert.areEqual('Saturday', mine.availability[0].dayOfWeek, 'Her Saturday');
        Assert.areEqual('08:00', mine.availability[0].startTime, 'From 08:00');
        Assert.areEqual('11:00', mine.availability[0].endTime, 'To 11:00');
        Assert.areEqual(25, mine.maxDistanceKm, 'Ava will travel 25 km');
    }

    @IsTest
    static void replacesSkillsAndAvailability() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        Contact ben = personWhoTravels(40, UserInfo.getUserId());
        PW_Skill__c forklift = skill('Forklift', 'Skill');
        PW_Skill__c spanish = skill('Spanish', 'Language');
        giveSkill(ava.Id, forklift.Id, 'Beginner');
        giveSlot(ava.Id, 'Monday', 18);
        PW_SkillsAndAvailabilityDto value = answers(
            skillInput(spanish.Id, 'Expert'),
            slotInput('Saturday', '08:00', '12:00')
        );
        value.maxDistanceKm = 25;

        PW_SkillsAndAvailabilityDto saved;
        Integer queries;
        Integer statements;
        System.runAs(userWith(new List<String>())) {
            Test.startTest();
            saved = new PW_MatchingSkillsService().saveMySkillsAndAvailability(signedIn(ava.Id), value);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }

        Assert.isTrue(queries <= 3, 'Within 3 queries, used ' + queries);
        Assert.isTrue(statements <= 5, 'Within 5 DML statements, used ' + statements);
        Assert.areEqual(spanish.Id, saved.skills[0].skillId, 'The answer shows the saved skill');
        Assert.areEqual(25, saved.maxDistanceKm, 'The answer shows the saved travel distance');
        Assert.areEqual(25, distanceOf(ava.Id), 'Ava will travel 25 km');
        Assert.areEqual(40, distanceOf(ben.Id), 'Only the signed-in person\'s distance changes');
        Assert.areEqual('12:00', saved.availability[0].endTime, 'The answer shows the saved slot');
        List<PW_Volunteer_Skill__c> skills = [
            SELECT PW_Skill__c, PW_Level__c
            FROM PW_Volunteer_Skill__c
            WHERE PW_Contact__c = :ava.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(1, skills.size(), 'Exactly one skill');
        Assert.areEqual(spanish.Id, skills[0].PW_Skill__c, 'Forklift is gone and Spanish is saved');
        Assert.areEqual('Expert', skills[0].PW_Level__c, 'At the chosen level');
        List<PW_Availability__c> slots = [
            SELECT PW_Day_Of_Week__c, PW_Start_Time__c, PW_End_Time__c
            FROM PW_Availability__c
            WHERE PW_Contact__c = :ava.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(1, slots.size(), 'Exactly one slot');
        Assert.areEqual('Saturday', slots[0].PW_Day_Of_Week__c, 'The Monday slot is gone');
        Assert.areEqual(Time.newInstance(8, 0, 0, 0), slots[0].PW_Start_Time__c, 'Starts at 08:00');
        Assert.areEqual(Time.newInstance(12, 0, 0, 0), slots[0].PW_End_Time__c, 'Ends at 12:00');
    }

    @IsTest
    static void keepsTheRecordOfASkillThatStays() {
        Contact ava = personWhoTravels(10, UserInfo.getUserId());
        PW_Skill__c forklift = skill('Forklift', 'Skill');
        PW_Skill__c spanish = skill('Spanish', 'Language');
        giveSkill(ava.Id, forklift.Id, 'Beginner');
        giveSkill(ava.Id, spanish.Id, 'Expert');
        giveSkill(ava.Id, spanish.Id, 'Expert');
        Id forkliftRecord = [SELECT Id FROM PW_Volunteer_Skill__c WHERE PW_Skill__c = :forklift.Id WITH SYSTEM_MODE].Id;
        PW_SkillsAndAvailabilityDto value = answers(skillInput(forklift.Id, 'Advanced'), null);
        value.skills.add(skillInput(spanish.Id, 'Expert'));

        System.runAs(userWith(new List<String>())) {
            new PW_MatchingSkillsService().saveMySkillsAndAvailability(signedIn(ava.Id), value);
        }

        PW_Volunteer_Skill__c kept = [
            SELECT Id, PW_Level__c, PW_Verified__c
            FROM PW_Volunteer_Skill__c
            WHERE PW_Skill__c = :forklift.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(forkliftRecord, kept.Id, 'The same record is kept');
        Assert.areEqual('Advanced', kept.PW_Level__c, 'With the new level');
        Assert.isTrue(kept.PW_Verified__c, 'Staff verification is kept');
        Assert.isNull(distanceOf(ava.Id), 'A blank distance saves as any distance');
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Volunteer_Skill__c WHERE PW_Skill__c = :spanish.Id WITH SYSTEM_MODE],
            'A repeated skill is saved once'
        );
    }

    @IsTest
    static void refusesAnEndBeforeTheStart() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        giveSlot(ava.Id, 'Monday', 18);

        System.runAs(userWith(new List<String>())) {
            try {
                new PW_MatchingSkillsService()
                    .saveMySkillsAndAvailability(
                        signedIn(ava.Id),
                        answers(null, slotInput('Saturday', '12:00', '08:00'))
                    );
                Assert.fail('An end before the start must be refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Mat_Bad_Time', error.getLabelKey(), 'Refused with the bad time message');
            }
        }
        Assert.areEqual(1, recordsOf(ava.Id), 'Nothing changed');
    }

    @IsTest
    static void refusesBadAnswers() {
        Contact ava = personWhoTravels(10, UserInfo.getUserId());
        PW_Skill__c forklift = skill('Forklift', 'Skill');
        PW_Skill__c retired = (PW_Skill__c) PW_TestDataFactoryPeople.skill().put('PW_Active__c', false).insertOne();
        giveSkill(ava.Id, forklift.Id, 'Expert');
        PW_AvailabilitySlotDto backwards = slotInput('Saturday', '08:00', '12:00');
        backwards.effectiveFrom = Date.today();
        backwards.effectiveTo = Date.today().addDays(-1);
        String slotJson = '{"dayOfWeek":"Monday","startTime":"08:00","endTime":"09:00"}';
        PW_SkillsAndAvailabilityDto tooMany = answers(null, null);
        tooMany.availability = (List<PW_AvailabilitySlotDto>) JSON.deserialize(
            '[' + (slotJson + ',').repeat(PW_MatchingSkillsService.MAX_ITEMS) + slotJson + ']',
            List<PW_AvailabilitySlotDto>.class
        );
        PW_SkillsAndAvailabilityDto noDistance = answers(null, null);
        noDistance.maxDistanceKm = 0;
        PW_SkillsAndAvailabilityDto belowZero = answers(null, null);
        belowZero.maxDistanceKm = -5;
        PW_SkillsAndAvailabilityDto tooFar = answers(null, null);
        tooFar.maxDistanceKm = PW_MatchingSkillsService.MAX_DISTANCE_KM + 1;
        List<PW_SkillsAndAvailabilityDto> cases = new List<PW_SkillsAndAvailabilityDto>{
            null,
            answers(null, slotInput('Saturday', '25:00', '26:00')),
            answers(null, slotInput('Someday', '08:00', '12:00')),
            answers(null, slotInput('Saturday', null, '12:00')),
            answers(skillInput(forklift.Id, 'Wizard'), null),
            answers(skillInput(retired.Id, 'Expert'), null),
            answers(null, backwards),
            tooMany,
            noDistance,
            belowZero,
            tooFar
        };

        System.runAs(userWith(new List<String>())) {
            for (PW_SkillsAndAvailabilityDto value : cases) {
                try {
                    new PW_MatchingSkillsService().saveMySkillsAndAvailability(signedIn(ava.Id), value);
                    Assert.fail('A bad answer must be refused: ' + JSON.serialize(value).left(200));
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'Refused as a validation error');
                }
            }
        }
        Assert.areEqual(1, recordsOf(ava.Id), 'Nothing changed');
        Assert.areEqual(10, distanceOf(ava.Id), 'The distance did not change');
    }

    @IsTest
    static void refusesASkillIdThatIsNotASkill() {
        List<Contact> people = PW_TestDataFactory.createContacts(2);

        System.runAs(userWith(new List<String>())) {
            try {
                new PW_MatchingSkillsService()
                    .saveMySkillsAndAvailability(
                        signedIn(people[0].Id),
                        answers(skillInput(people[1].Id, 'Expert'), null)
                    );
                Assert.fail('A Contact Id as a skill must be refused');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.areEqual('PW_Error_Not_Authorized', error.getLabelKey(), 'Refused as not authorized');
            }
        }
        Assert.areEqual(0, recordsOf(people[0].Id) + recordsOf(people[1].Id), 'No skill is saved for anyone');
    }

    @IsTest
    static void refusesAnIdentityWithoutTheSelfScope() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        List<PW_Identity> identities = new List<PW_Identity>{
            null,
            new PW_Identity(ava.Id, PW_Identity.MODE_KIOSK, null)
        };
        System.runAs(userWith(new List<String>())) {
            for (PW_Identity identity : identities) {
                Integer before = Limits.getQueries();
                try {
                    new PW_MatchingSkillsService().getMySkillsAndAvailability(identity);
                    Assert.fail('Reading without the self scope must be refused');
                } catch (PW_Exception.NotAuthorizedException error) {
                    Assert.areEqual('PW_Error_Not_Authorized', error.getLabelKey(), 'Refused as not authorized');
                }
                try {
                    new PW_MatchingSkillsService().saveMySkillsAndAvailability(identity, answers(null, null));
                    Assert.fail('Saving without the self scope must be refused');
                } catch (PW_Exception.NotAuthorizedException error) {
                    Assert.areEqual('PW_Error_Not_Authorized', error.getLabelKey(), 'Refused as not authorized');
                }
                Assert.areEqual(before, Limits.getQueries(), 'No query runs before the identity check');
            }
        }
    }

    @IsTest
    static void givesStaffOneVolunteersSkillsAndAvailability() {
        User staff = userWith(new List<String>{ 'PW_Coordinator' });
        Contact ava = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{ new Map<SObjectField, Object>{ Contact.OwnerId => staff.Id } }
        )[0];
        PW_Skill__c forklift = skill('Forklift', 'Skill');
        giveSkill(ava.Id, forklift.Id, 'Expert');
        giveSlot(ava.Id, 'Saturday', 8);

        PW_SkillsAndAvailabilityDto result;
        Integer queries;
        System.runAs(staff) {
            Test.startTest();
            result = new PW_MatchingSkillsService().getSkillsAndAvailability(ava.Id);
            queries = Limits.getQueries();
            Test.stopTest();
        }

        Assert.isTrue(queries <= 3, 'Within 3 queries, used ' + queries);
        Assert.areEqual(forklift.Id, result.skills[0].skillId, 'Ava has Forklift');
        Assert.areEqual('Saturday', result.availability[0].dayOfWeek, 'Ava is free Saturday');
        Assert.areEqual('08:00', result.availability[0].startTime, 'From 08:00');
    }

    @IsTest
    static void refusesStaffAPersonWhoIsNotThere() {
        User staff = userWith(new List<String>{ 'PW_Coordinator' });
        Contact gone = PW_TestDataFactory.createContacts(1)[0];
        Contact hidden = PW_TestDataFactory.createContacts(1)[0];
        Database.delete(gone, AccessLevel.SYSTEM_MODE);
        PW_Skill__c notAPerson = skill('Forklift', 'Skill');

        System.runAs(staff) {
            for (Id contactId : new List<Id>{ gone.Id, hidden.Id, notAPerson.Id, null }) {
                try {
                    new PW_MatchingSkillsService().getSkillsAndAvailability(contactId);
                    Assert.fail('A missing person must be refused: ' + contactId);
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Not_Found', error.getLabelKey(), 'Refused as not found');
                }
            }
        }
    }

    @IsTest
    static void refusesStaffWithoutPortwoodAccess() {
        User outsider = userWith(new List<String>());
        Contact ava = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{ new Map<SObjectField, Object>{ Contact.OwnerId => outsider.Id } }
        )[0];
        giveSkill(ava.Id, skill('Forklift', 'Skill').Id, 'Expert');

        PW_SkillsAndAvailabilityDto result;
        System.runAs(outsider) {
            try {
                result = new PW_MatchingSkillsService().getSkillsAndAvailability(ava.Id);
                Assert.fail('A user without access must be refused');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.areEqual('PW_Error_Not_Authorized', error.getLabelKey(), 'Refused as not authorized');
            }
        }
        Assert.isNull(result, 'No skills come back');
    }

    @IsTest
    static void givesStaffEachPersonsTravelDistance() {
        User staff = userWith(new List<String>{ 'PW_Coordinator' });
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer km = 1; km <= 200; km++) {
            rows.add(new Map<SObjectField, Object>{ Contact.PW_Max_Distance_Km__c => km, Contact.OwnerId => staff.Id });
        }
        List<Contact> people = PW_TestDataFactory.createContacts(rows);

        System.runAs(staff) {
            PW_MatchingSkillsService service = new PW_MatchingSkillsService();
            Test.startTest();
            for (Integer i = 0; i < people.size(); i += 7) {
                Integer before = Limits.getQueries();
                PW_SkillsAndAvailabilityDto result = service.getSkillsAndAvailability(people[i].Id);
                Assert.areEqual(i + 1, result.maxDistanceKm, 'Each person\'s own distance');
                Assert.isTrue(Limits.getQueries() - before <= 3, 'Each read within 3 queries');
            }
            Test.stopTest();
        }
    }
}
