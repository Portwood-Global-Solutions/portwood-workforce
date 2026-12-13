@IsTest
private class PW_TestDataFactoryLookalikeTest {
    @IsTest
    static void namedLikeTheFactoryButNotIt() {
        insert new Account(Name = 'Not allowed');
    }
}
