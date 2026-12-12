namespace Swallow.Windows.Contracts;

public interface IOcrService
{
    Task<string> RecognizeAsync(byte[] png);
}
