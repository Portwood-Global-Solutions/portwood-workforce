/**
 * GRP-009: the members card (pwGroupMembers) sends addMembers its members as
 * [{ contactId, role }]. Aura fills PW_MemberInputDto through its property setters, so these tests
 * read the card's exact payload into the DTO the way Aura does and check both values reach the
 * Groups service through PW_GroupsController.
 */
@IsTest(testFor='ApexClass:PW_GroupsController, ApexClass:PW_MemberInputDto')
private class PW_GroupMembersCardTest {
    private static final String ROLE_MEMBER = 'Member';
    private static final Integer BULK_SIZE = 200;

    /** Records what the controller hands the Groups part. Every other operation is not used. */
    private class CapturingGroups implements PW_IGroupsGroupsService {
        Id groupId;
        List<PW_MemberInputDto> members;

        /**
         * Not used by the card.
         * @param draft unused
         * @return never returns
         */
        public PW_GroupViewDto saveGroup(PW_GroupDraftDto draft) {
            throw new IllegalArgumentException('saveGroup is not part of the members card');
        }

        /**
         * Keeps what the controller passed.
         * @param groupId the group
         * @param members the members, as Aura read them
         * @return an empty list
         */
        public List<PW_GroupMemberViewDto> addMembers(Id groupId, List<PW_MemberInputDto> members) {
            this.groupId = groupId;
            this.members = members;
            return new List<PW_GroupMemberViewDto>();
        }

        /**
         * Not used by the card.
         * @param identity unused
         * @return never returns
         */
        public PW_MyGroupDto getMyGroup(PW_Identity identity) {
            throw new IllegalArgumentException('getMyGroup is not part of the members card');
        }

        /**
         * Not used by the card.
         * @param identity unused
         * @param members unused
         * @return never returns
         */
        public List<PW_GroupMemberViewDto> addMyGroupMembers(PW_Identity identity, List<PW_MemberInputDto> members) {
            throw new IllegalArgumentException('addMyGroupMembers is not part of the members card');
        }

        /**
         * Not used by the card.
         * @param identity unused
         * @param memberId unused
         * @return never returns
         */
        public PW_MyGroupDto removeMyGroupMember(PW_Identity identity, Id memberId) {
            throw new IllegalArgumentException('removeMyGroupMember is not part of the members card');
        }
    }

    /** Answers getGroup with a group of the given size, as the Directory part would. */
    private class ListingDirectory implements PW_IGroupsDirectoryService {
        Id askedFor;
        Integer size;

        ListingDirectory(Integer size) {
            this.size = size;
        }

        /**
         * Not used by the card.
         * @param sortBy unused
         * @param afterGroupId unused
         * @return never returns
         */
        public List<PW_GroupViewDto> listGroups(String sortBy, Id afterGroupId) {
            throw new IllegalArgumentException('listGroups is not part of the members card');
        }

        /**
         * Lists size members for the group.
         * @param groupId the group
         * @return the group and its members
         */
        public PW_GroupDetailDto getGroup(Id groupId) {
            askedFor = groupId;
            PW_GroupDetailDto detail = new PW_GroupDetailDto();
            detail.details = new PW_GroupViewDto();
            detail.details.groupId = groupId;
            detail.members = new List<PW_GroupMemberViewDto>();
            for (Integer serial = 1; serial <= size; serial++) {
                PW_GroupMemberViewDto row = new PW_GroupMemberViewDto();
                row.contactId = PW_GroupMembersCardTest.fakeId(Contact.SObjectType, serial);
                row.name = 'Person ' + serial;
                row.role = PW_GroupMembersCardTest.ROLE_MEMBER;
                detail.members.add(row);
            }
            return detail;
        }
    }

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Id fakeId(SObjectType objectType, Integer serial) {
        String prefix = objectType.getDescribe().getKeyPrefix();
        return Id.valueOf(prefix + String.valueOf(serial).leftPad(12, '0'));
    }

    /**
     * The members part of the card's payload, as the Jest test pins it.
     * @param contactIds the people picked
     * @return the JSON the card sends as members
     */
    private static String payloadFor(List<Id> contactIds) {
        List<Map<String, Object>> picks = new List<Map<String, Object>>();
        for (Id contactId : contactIds) {
            picks.add(new Map<String, Object>{ 'contactId' => contactId, 'role' => ROLE_MEMBER });
        }
        return JSON.serialize(picks);
    }

    private static List<PW_MemberInputDto> readAsAura(String payload) {
        return (List<PW_MemberInputDto>) JSON.deserialize(payload, List<PW_MemberInputDto>.class);
    }

    @IsTest
    static void theCardPayloadFillsBothFields() {
        System.runAs(runner()) {
            Id contactId = fakeId(Contact.SObjectType, 1);
            List<PW_MemberInputDto> members = readAsAura(payloadFor(new List<Id>{ contactId }));

            Assert.areEqual(1, members.size(), 'One pick should give one member');
            Assert.areEqual(contactId, members[0].contactId, 'The contact Id should land in the DTO');
            Assert.areEqual(ROLE_MEMBER, members[0].role, 'The role should land in the DTO');
            Assert.isNull(members[0].firstName, 'The card sends no first name for an existing person');
        }
    }

    @IsTest
    static void aNewPersonPayloadFillsEveryField() {
        System.runAs(runner()) {
            String payload = JSON.serialize(
                new List<Map<String, Object>>{
                    new Map<String, Object>{
                        'firstName' => 'Ana',
                        'lastName' => 'Ruiz',
                        'email' => 'ana@example.org',
                        'birthdate' => '2012-05-01',
                        'role' => 'Minor'
                    }
                }
            );
            PW_MemberInputDto member = readAsAura(payload)[0];

            Assert.isNull(member.contactId, 'A new person has no contact Id');
            Assert.areEqual('Ana', member.firstName, 'The first name should land in the DTO');
            Assert.areEqual('Ruiz', member.lastName, 'The last name should land in the DTO');
            Assert.areEqual('ana@example.org', member.email, 'The email should land in the DTO');
            Assert.areEqual(Date.newInstance(2012, 5, 1), member.birthdate, 'The birthdate should land in the DTO');
            Assert.areEqual('Minor', member.role, 'The role should land in the DTO');

            PW_MemberInputDto built = new PW_MemberInputDto();
            built.firstName = member.firstName;
            built.lastName = member.lastName;
            built.email = member.email;
            built.birthdate = member.birthdate;
            built.role = member.role;
            Assert.areEqual(JSON.serialize(member), JSON.serialize(built), 'Setting each property should match');
        }
    }

    @IsTest
    static void theControllerHandsBothFieldsToTheService() {
        System.runAs(runner()) {
            CapturingGroups groups = new CapturingGroups();
            PW_ServiceRegistry.setOverride('PW_GroupsGroupsService', groups);
            Id groupId = fakeId(PW_Volunteer_Group__c.SObjectType, 1);
            Id contactId = fakeId(Contact.SObjectType, 2);

            Test.startTest();
            PW_GroupsController.addMembers(groupId, readAsAura(payloadFor(new List<Id>{ contactId })));
            Test.stopTest();

            Assert.areEqual(groupId, groups.groupId, 'The group Id should reach the service');
            Assert.areEqual(contactId, groups.members[0].contactId, 'The contact Id should reach the service');
            Assert.areEqual(ROLE_MEMBER, groups.members[0].role, 'The role should reach the service');
        }
    }

    @IsTest
    static void twoHundredPicksAllKeepTheirFields() {
        System.runAs(runner()) {
            List<Id> contactIds = new List<Id>();
            for (Integer serial = 1; serial <= BULK_SIZE; serial++) {
                contactIds.add(fakeId(Contact.SObjectType, serial));
            }

            Test.startTest();
            List<PW_MemberInputDto> members = readAsAura(payloadFor(contactIds));
            Test.stopTest();

            Assert.areEqual(BULK_SIZE, members.size(), 'Every pick should become a member');
            for (Integer index = 0; index < BULK_SIZE; index++) {
                Assert.areEqual(contactIds[index], members[index].contactId, 'Each contact Id should land in order');
                Assert.areEqual(ROLE_MEMBER, members[index].role, 'Each role should land');
            }
        }
    }

    @IsTest
    static void theCardReadsEveryoneInTheGroupThroughTheController() {
        System.runAs(runner()) {
            ListingDirectory directory = new ListingDirectory(6);
            PW_ServiceRegistry.setOverride('PW_GroupsDirectoryService', directory);
            Id groupId = fakeId(PW_Volunteer_Group__c.SObjectType, 1);

            Test.startTest();
            PW_GroupDetailDto detail = PW_GroupsController.getGroup(groupId);
            Test.stopTest();

            Assert.areEqual(groupId, directory.askedFor, 'The card should ask for its own group');
            Assert.areEqual(6, detail.members.size(), 'The card should get every member of the group');
            Assert.areEqual('Person 1', detail.members[0].name, 'Each member should come with a name');
        }
    }

    @IsTest
    static void aGroupOfTwoHundredComesBackWhole() {
        System.runAs(runner()) {
            PW_ServiceRegistry.setOverride('PW_GroupsDirectoryService', new ListingDirectory(BULK_SIZE));

            Test.startTest();
            PW_GroupDetailDto detail = PW_GroupsController.getGroup(fakeId(PW_Volunteer_Group__c.SObjectType, 2));
            Test.stopTest();

            Assert.areEqual(BULK_SIZE, detail.members.size(), 'All 200 members should reach the card');
        }
    }
}
