using Checkout;

namespace Checkout.SmokeTests;

// The trap: this is what a "user sees the success screen" check proves. It passes on the buggy code.
public class SuccessScreenTests
{
    [Fact]
    public async Task Customer_sees_success_after_retrying_a_timed_out_checkout()
    {
        var provider = new FakePaymentProvider();
        var checkout = new CheckoutService(provider);
        var order = new Order("order-1001", "cust-42", 59.90m);

        provider.TimeOutAfterNextCharge();
        await checkout.CheckoutAsync(order);
        var retry = await checkout.CheckoutAsync(order);

        Assert.True(retry.Success);
        Assert.Equal("Payment received. Thank you!", retry.Message);
    }
}
