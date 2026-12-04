namespace Checkout;

public sealed record Order(string OrderId, string CustomerId, decimal Total);

public sealed record CheckoutResult(bool Success, string? ChargeId, string Message)
{
    public static CheckoutResult Paid(string chargeId) => new(true, chargeId, "Payment received. Thank you!");
    public static CheckoutResult Pending(string message) => new(false, null, message);
}

public sealed class CheckoutService(IPaymentProvider payments)
{
    public async Task<CheckoutResult> CheckoutAsync(Order order, CancellationToken ct = default)
    {
        var request = new ChargeRequest(order.CustomerId, order.Total, Guid.NewGuid().ToString("N"));

        try
        {
            var charge = await payments.ChargeAsync(request, ct);
            return CheckoutResult.Paid(charge.ChargeId);
        }
        catch (PaymentTimeoutException)
        {
            return CheckoutResult.Pending("We couldn't confirm your payment. Please try again.");
        }
    }
}
