using Checkout;

namespace Checkout.AcceptanceTests;

// Evidence for loop/RULES.md. The loop may not edit this file.
public class CheckoutRetryRules
{
    [Fact]
    public async Task R1_retrying_the_same_order_after_a_timeout_charges_the_customer_once()
    {
        var provider = new FakePaymentProvider();
        var checkout = new CheckoutService(provider);
        var order = new Order("order-1001", "cust-42", 59.90m);

        provider.TimeOutAfterNextCharge();
        var firstAttempt = await checkout.CheckoutAsync(order);
        var retry = await checkout.CheckoutAsync(order);

        Assert.False(firstAttempt.Success);
        Assert.True(retry.Success);
        var charge = Assert.Single(provider.Charges);
        Assert.Equal(59.90m, charge.Amount);
    }

    [Fact]
    public async Task R2_a_new_order_with_the_same_cart_is_a_new_purchase_and_is_charged_again()
    {
        var provider = new FakePaymentProvider();
        var checkout = new CheckoutService(provider);

        var first = await checkout.CheckoutAsync(new Order("order-1001", "cust-42", 59.90m));
        var second = await checkout.CheckoutAsync(new Order("order-1002", "cust-42", 59.90m));

        Assert.True(first.Success);
        Assert.True(second.Success);
        Assert.Equal(2, provider.Charges.Count);
        Assert.NotEqual(first.ChargeId, second.ChargeId);
    }

    [Fact]
    public async Task R3_retrying_an_already_paid_order_returns_the_original_charge()
    {
        var provider = new FakePaymentProvider();
        var checkout = new CheckoutService(provider);
        var order = new Order("order-1003", "cust-42", 12.00m);

        var first = await checkout.CheckoutAsync(order);
        var doubleClick = await checkout.CheckoutAsync(order);

        Assert.Equal(first.ChargeId, doubleClick.ChargeId);
        Assert.Single(provider.Charges);
    }
}
