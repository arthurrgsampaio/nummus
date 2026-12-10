import NummusCore
import Testing

@Test
func incrementsCounter() {
    #expect(Counter.increment(0) == 1)
    #expect(Counter.increment(41) == 42)
}

@Test
func rejectsOverflow() {
    #expect(Counter.increment(Int.max) == nil)
}
