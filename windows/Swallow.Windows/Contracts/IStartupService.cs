namespace Swallow.Windows.Contracts;

public interface IStartupService
{
    bool IsEnabled();
    bool SetEnabled(bool enabled);
}
